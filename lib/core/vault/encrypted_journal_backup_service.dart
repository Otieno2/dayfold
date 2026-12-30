import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

import '../database/dayfold_database.dart';
import 'vault_database_session.dart';
import 'vault_session_manager.dart';

/// A verified summary of a Dayfold encrypted journal backup.
final class JournalBackupSummary {
  const JournalBackupSummary({
    required this.vaultId,
    required this.createdAt,
    required this.entryCount,
  });

  final String vaultId;
  final DateTime createdAt;

  /// Includes soft-deleted rows so a restore preserves the original state.
  final int entryCount;
}

/// Creates and restores portable, authenticated backups of the local journal.
///
/// Entry payloads are already encrypted with the vault's entries key. The
/// complete snapshot (including opaque IDs and timestamps) is encrypted again
/// with the independent backups-purpose key before it is written to disk.
final class EncryptedJournalBackupService {
  EncryptedJournalBackupService({
    required VaultDatabaseSession databaseSession,
    required VaultSessionManager vaultSession,
    Xchacha20? cipher,
  }) : _databaseSession = databaseSession,
       _vaultSession = vaultSession,
       _cipher = cipher ?? Xchacha20.poly1305Aead();

  static const int _formatVersion = 1;
  static const int _supportedDatabaseSchemaVersion = 1;
  static const String _cipherName = 'xchacha20-poly1305';
  static const int _nonceLength = 24;
  static const int _macLength = 16;
  static const int _maximumEntries = 50000;
  static const int _maximumPayloadBytes = 64 * 1024 * 1024;
  static const int _maximumBackupFileBytes = 96 * 1024 * 1024;
  static const int _maximumEntryPayloadBytes = 2 * 1024 * 1024;

  static final RegExp _vaultIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final RegExp _entryIdPattern = RegExp(r'^[A-Za-z0-9_-]{24}$');

  final VaultDatabaseSession _databaseSession;
  final VaultSessionManager _vaultSession;
  final Xchacha20 _cipher;

  /// Writes a complete snapshot to [destinationPath].
  ///
  /// The snapshot is read within one database transaction. It includes deleted
  /// rows and encrypted entry payloads, but never plaintext titles or bodies.
  Future<JournalBackupSummary> exportToFile({
    required String destinationPath,
  }) async {
    if (destinationPath.trim().isEmpty) {
      throw ArgumentError.value(destinationPath, 'destinationPath');
    }
    final String vaultId = _requireActiveVault();
    final DayfoldDatabase database = _databaseSession.database;

    final List<JournalEntryRow> rows = await database.transaction(() {
      return database.select(database.journalEntries).get();
    });
    if (rows.length > _maximumEntries) {
      throw StateError('This journal contains too many records for this backup format.');
    }
    final int estimatedPayloadSize = rows.fold<int>(
      0,
      (int total, JournalEntryRow row) {
        if (row.encryptedPayload.length > _maximumEntryPayloadBytes) {
          throw StateError(
            'A journal record exceeds the supported backup record size.',
          );
        }
        // Base64 expands ciphertext by at most 4/3. Reserve 256 bytes for
        // each row's JSON metadata so the size is checked before serialization.
        return total + ((row.encryptedPayload.length + 2) ~/ 3) * 4 + 256;
      },
    );
    if (estimatedPayloadSize > _maximumPayloadBytes) {
      throw StateError('This journal is too large for the current backup format.');
    }

    final DateTime createdAt = DateTime.now().toUtc();
    final String createdAtText = createdAt.toIso8601String();
    final List<Map<String, Object?>> serializedRows = rows
        .map(_serializeRow)
        .toList(growable: false);

    final Uint8List clearBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, Object?>{
          'formatVersion': _formatVersion,
          'databaseSchemaVersion': database.schemaVersion,
          'vaultId': vaultId,
          'createdAt': createdAtText,
          'entryCount': rows.length,
          'entries': serializedRows,
        }),
      ),
    );

    if (clearBytes.length > _maximumPayloadBytes) {
      clearBytes.fillRange(0, clearBytes.length, 0);
      throw StateError('This journal is too large for the current backup format.');
    }

    try {
      final Uint8List backupKey = await _vaultSession.derivePurposeKey(
        purpose: 'backups',
      );
      try {
        final SecretBox encrypted = await _cipher.encrypt(
          clearBytes,
          secretKey: SecretKey(backupKey),
          aad: _associatedData(),
        );
        final Uint8List fileBytes = Uint8List.fromList(
          utf8.encode(
            jsonEncode(<String, Object?>{
              'formatVersion': _formatVersion,
              'cipher': _cipherName,
              'nonce': _encode(encrypted.nonce),
              'cipherText': _encode(encrypted.cipherText),
              'mac': _encode(encrypted.mac.bytes),
            }),
          ),
        );

        try {
          if (fileBytes.length > _maximumBackupFileBytes) {
            throw StateError(
              'The generated backup exceeds the supported file size.',
            );
          }
          await _writeAtomically(File(destinationPath), fileBytes);
        } finally {
          fileBytes.fillRange(0, fileBytes.length, 0);
        }
      } finally {
        backupKey.fillRange(0, backupKey.length, 0);
      }
    } finally {
      clearBytes.fillRange(0, clearBytes.length, 0);
    }

    return JournalBackupSummary(
      vaultId: vaultId,
      createdAt: createdAt,
      entryCount: rows.length,
    );
  }

  /// Authenticates and validates a backup before changing the local database.
  ///
  /// The backup must belong to the currently unlocked vault and use the
  /// currently supported database schema. Replacement is one Drift transaction:
  /// if any insert fails, the previous journal rows remain intact.
  Future<JournalBackupSummary> restoreFromFile({
    required String sourcePath,
  }) async {
    if (sourcePath.trim().isEmpty) {
      throw ArgumentError.value(sourcePath, 'sourcePath');
    }

    final String activeVaultId = _requireActiveVault();
    final File source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('The selected backup file does not exist.', sourcePath);
    }
    final int fileLength = await source.length();
    if (fileLength <= 0 || fileLength > _maximumBackupFileBytes) {
      throw const FormatException('The backup file has an unsupported size.');
    }

    final Uint8List fileBytes = await source.readAsBytes();
    if (fileBytes.length > _maximumBackupFileBytes) {
      fileBytes.fillRange(0, fileBytes.length, 0);
      throw const FormatException('The backup file has an unsupported size.');
    }
    Map<String, Object?> envelope;
    try {
      final Object? decoded = jsonDecode(utf8.decode(fileBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('The selected file is not a Dayfold backup.');
      }
      envelope = Map<String, Object?>.from(decoded);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('The selected file is not a valid Dayfold backup.');
    } finally {
      fileBytes.fillRange(0, fileBytes.length, 0);
    }

    if (envelope['formatVersion'] != _formatVersion ||
        envelope['cipher'] != _cipherName) {
      throw const FormatException('This Dayfold backup format is not supported.');
    }

    final List<int> nonce = _decode(
      envelope['nonce'],
      field: 'nonce',
      expectedLength: _nonceLength,
    );
    final List<int> cipherText = _decode(
      envelope['cipherText'],
      field: 'ciphertext',
      expectedLength: null,
    );
    final List<int> mac = _decode(
      envelope['mac'],
      field: 'authentication tag',
      expectedLength: _macLength,
    );

    final Uint8List backupKey = await _vaultSession.derivePurposeKey(
      purpose: 'backups',
    );
    Uint8List clearBytes;
    try {
      try {
        clearBytes = Uint8List.fromList(
          await _cipher.decrypt(
            SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
            secretKey: SecretKey(backupKey),
            aad: _associatedData(),
          ),
        );
      } catch (_) {
        throw const FormatException(
          'Backup authentication failed. The file may be damaged or not belong to this vault.',
        );
      }
    } finally {
      backupKey.fillRange(0, backupKey.length, 0);
    }

    if (clearBytes.length > _maximumPayloadBytes) {
      clearBytes.fillRange(0, clearBytes.length, 0);
      throw const FormatException('The decrypted backup is too large.');
    }

    try {
      final Object? decoded = jsonDecode(utf8.decode(clearBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('The encrypted backup contents are invalid.');
      }
      final Map<String, Object?> payload = Map<String, Object?>.from(decoded);
      final String createdAtText = _readTimestamp(payload['createdAt']);
      final int entryCount = _readCount(payload['entryCount']);
      final List<JournalEntriesCompanion> restoredRows = _parsePayload(
        payload,
        expectedVaultId: activeVaultId,
        expectedCreatedAt: createdAtText,
        expectedEntryCount: entryCount,
      );

      final DayfoldDatabase database = _databaseSession.database;
      if (database.schemaVersion != _supportedDatabaseSchemaVersion ||
          payload['databaseSchemaVersion'] != database.schemaVersion) {
        throw const FormatException(
          'This backup uses a database version that this Dayfold build cannot restore.',
        );
      }

      await database.transaction(() async {
        await database.delete(database.journalEntries).go();
        if (restoredRows.isNotEmpty) {
          await database.batch((Batch batch) {
            batch.insertAll(database.journalEntries, restoredRows);
          });
        }
      });

      return JournalBackupSummary(
        vaultId: activeVaultId,
        createdAt: DateTime.parse(createdAtText).toUtc(),
        entryCount: restoredRows.length,
      );
    } finally {
      clearBytes.fillRange(0, clearBytes.length, 0);
    }
  }

  String _requireActiveVault() {
    final String? vaultId = _databaseSession.activeVaultId;
    if (!_databaseSession.isOpen || vaultId == null || !_vaultSession.isUnlocked) {
      throw StateError('Unlock the vault before creating or restoring a backup.');
    }
    return vaultId;
  }

  static Map<String, Object?> _serializeRow(JournalEntryRow row) {
    return <String, Object?>{
      'id': row.id,
      'encryptedPayload': _encode(row.encryptedPayload),
      'createdAt': row.createdAt.toUtc().toIso8601String(),
      'updatedAt': row.updatedAt.toUtc().toIso8601String(),
      'revision': row.revision,
      'isDeleted': row.isDeleted,
    };
  }

  static List<JournalEntriesCompanion> _parsePayload(
    Map<String, Object?> payload, {
    required String expectedVaultId,
    required String expectedCreatedAt,
    required int expectedEntryCount,
  }) {
    if (payload['formatVersion'] != _formatVersion ||
        payload['vaultId'] != expectedVaultId ||
        payload['createdAt'] != expectedCreatedAt ||
        payload['entryCount'] != expectedEntryCount ||
        payload['databaseSchemaVersion'] != _supportedDatabaseSchemaVersion) {
      throw const FormatException('The encrypted backup manifest is inconsistent.');
    }

    final Object? rawEntries = payload['entries'];
    if (rawEntries is! List ||
        rawEntries.length != expectedEntryCount ||
        rawEntries.length > _maximumEntries) {
      throw const FormatException('The encrypted backup entry list is invalid.');
    }

    final Set<String> seenIds = <String>{};
    final List<JournalEntriesCompanion> result = <JournalEntriesCompanion>[];

    for (final Object? rawEntry in rawEntries) {
      if (rawEntry is! Map<String, dynamic>) {
        throw const FormatException('A backup entry record is invalid.');
      }
      final String id = _readString(rawEntry['id'], 'entry identifier');
      if (!_entryIdPattern.hasMatch(id) || !seenIds.add(id)) {
        throw const FormatException('A backup contains an invalid or duplicate entry identifier.');
      }
      final List<int> encryptedPayload = _decode(
        rawEntry['encryptedPayload'],
        field: 'encrypted entry payload',
        expectedLength: null,
        maximumLength: _maximumEntryPayloadBytes,
      );
      final DateTime createdAt = DateTime.parse(
        _readTimestamp(rawEntry['createdAt']),
      ).toUtc();
      final DateTime updatedAt = DateTime.parse(
        _readTimestamp(rawEntry['updatedAt']),
      ).toUtc();
      final Object? rawRevision = rawEntry['revision'];
      final Object? rawDeleted = rawEntry['isDeleted'];
      if (rawRevision is! int || rawRevision < 1 || rawDeleted is! bool) {
        throw const FormatException('A backup entry has invalid revision metadata.');
      }

      result.add(
        JournalEntriesCompanion.insert(
          id: id,
          encryptedPayload: Uint8List.fromList(encryptedPayload),
          createdAt: createdAt,
          updatedAt: updatedAt,
          revision: Value<int>(rawRevision),
          isDeleted: Value<bool>(rawDeleted),
        ),
      );
    }

    return result;
  }

  static String _readString(Object? value, String field) {
    if (value is! String || value.isEmpty || value.length > 1024) {
      throw FormatException('Invalid $field in backup.');
    }
    return value;
  }

  static String _readTimestamp(Object? value) {
    if (value is! String || value.length > 40) {
      throw const FormatException('Invalid timestamp in backup.');
    }
    final DateTime? parsed = DateTime.tryParse(value);
    if (parsed == null || !parsed.isUtc || parsed.toIso8601String() != value) {
      throw const FormatException('Invalid timestamp in backup.');
    }
    return value;
  }

  static int _readCount(Object? value) {
    if (value is! int || value < 0 || value > _maximumEntries) {
      throw const FormatException('Invalid entry count in backup.');
    }
    return value;
  }

  static List<int> _associatedData() =>
      utf8.encode('dayfold:journal-backup:v1');

  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static List<int> _decode(
    Object? value, {
    required int? expectedLength,
    int? maximumLength,
    required String field,
  }) {
    if (value is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      throw FormatException('Invalid $field encoding in backup.');
    }
    try {
      final List<int> bytes = base64Url.decode(base64Url.normalize(value));
      if (_encode(bytes) != value ||
          (expectedLength != null && bytes.length != expectedLength) ||
          (maximumLength != null && bytes.length > maximumLength) ||
          bytes.isEmpty) {
        throw FormatException('Invalid $field length in backup.');
      }
      return bytes;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw FormatException('Invalid $field encoding in backup.');
    }
  }

  static Future<void> _writeAtomically(File destination, List<int> bytes) async {
    await destination.parent.create(recursive: true);
    final String suffix = math.Random.secure().nextInt(1 << 32).toRadixString(16);
    final File temporary = File(destination.path + '.' + suffix + '.tmp');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      try {
        await temporary.rename(destination.path);
      } on FileSystemException {
        if (!await destination.exists()) rethrow;
        final File previous = File(destination.path + '.' + suffix + '.previous');
        await destination.rename(previous.path);
        try {
          await temporary.rename(destination.path);
          await previous.delete();
        } catch (_) {
          if (!await destination.exists() && await previous.exists()) {
            await previous.rename(destination.path);
          }
          rethrow;
        }
      }
    } finally {
      if (await temporary.exists()) {
        await temporary.delete();
      }
    }
  }
}
