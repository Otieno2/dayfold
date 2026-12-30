import 'dart:convert';
import 'dart:io';

import 'package:dayfold/core/journal/encrypted_journal_repository.dart';
import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:dayfold/core/vault/encrypted_journal_backup_service.dart';
import 'package:dayfold/core/vault/vault_database_session.dart';
import 'package:dayfold/core/vault/vault_recovery_service.dart';
import 'package:dayfold/core/vault/vault_session_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const String vaultId = 'journal_backup_test_vault';
  const String passphrase = 'a backup recovery phrase long enough';

  late Directory temporaryDirectory;
  late File databaseFile;
  late File backupFile;
  late VaultSessionManager vaultSession;
  late VaultRecoveryEnvelope recoveryEnvelope;
  late VaultDatabaseSession databaseSession;
  late EncryptedJournalRepository repository;
  late EncryptedJournalBackupService backupService;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'dayfold-journal-backup-',
    );
    databaseFile = File(temporaryDirectory.path + '/journal.db');
    backupFile = File(temporaryDirectory.path + '/journal.dayfold-backup');

    final VaultRecoveryService recoveryService = VaultRecoveryService();
    final _MemorySecureKeyValueStore secureStore =
        _MemorySecureKeyValueStore();
    vaultSession = VaultSessionManager(
      recoveryService: recoveryService,
      deviceKeyStore: DeviceVaultKeyStore(keyValueStore: secureStore),
    );
    databaseSession = VaultDatabaseSession(
      databaseFile: databaseFile,
      vaultSession: vaultSession,
    );

    recoveryEnvelope = await vaultSession.createVault(
      vaultId: vaultId,
      recoveryPassphrase: passphrase,
    );
    await databaseSession.openForActiveVault();

    repository = EncryptedJournalRepository(
      databaseSession: databaseSession,
      vaultSession: vaultSession,
    );
    backupService = EncryptedJournalBackupService(
      databaseSession: databaseSession,
      vaultSession: vaultSession,
    );
  });

  tearDown(() async {
    if (databaseSession.isOpen || vaultSession.isUnlocked) {
      await databaseSession.lock();
    }
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('exports an authenticated file without plaintext journal text', () async {
    await repository.createEntry(
      title: 'Private backup title 7f31',
      body: 'Private backup body 9a42',
    );

    final summary = await backupService.exportToFile(
      destinationPath: backupFile.path,
    );

    expect(summary.vaultId, vaultId);
    expect(summary.entryCount, 1);
    expect(await backupFile.exists(), isTrue);

    final String backupText = await backupFile.readAsString();
    expect(backupText, isNot(contains('Private backup title 7f31')));
    expect(backupText, isNot(contains('Private backup body 9a42')));
    expect(backupText, contains('xchacha20-poly1305'));
  });

  test('restores the exact journal snapshot including deleted rows', () async {
    final original = await repository.createEntry(
      title: 'Original title',
      body: 'Original body',
    );
    final deleted = await repository.createEntry(
      title: 'Deleted title',
      body: 'Deleted body',
    );
    await repository.deleteEntry(entryId: deleted.id);

    final backup = await backupService.exportToFile(
      destinationPath: backupFile.path,
    );
    expect(backup.entryCount, 2);

    await repository.updateEntry(
      entry: original,
      title: 'Changed after backup',
      body: 'This should be replaced by the snapshot.',
    );
    await repository.createEntry(
      title: 'Created after backup',
      body: 'This entry should disappear after restore.',
    );

    final restored = await backupService.restoreFromFile(
      sourcePath: backupFile.path,
    );

    expect(restored.entryCount, 2);
    final entries = await repository.listEntries();
    expect(entries, hasLength(1));
    expect(entries.single.id, original.id);
    expect(entries.single.title, 'Original title');
    expect(entries.single.body, 'Original body');

    final rawRows = await databaseSession.database
        .select(databaseSession.database.journalEntries)
        .get();
    expect(rawRows, hasLength(2));
    expect(rawRows.where((row) => row.isDeleted), hasLength(1));
  });

  test('restores a backup on a fresh installation after key recovery', () async {
    await repository.createEntry(
      title: 'Portable journal title',
      body: 'This entry must survive a clean-device restore.',
    );
    await backupService.exportToFile(destinationPath: backupFile.path);

    final Directory freshDirectory = await Directory.systemTemp.createTemp(
      'dayfold-fresh-restore-',
    );
    final VaultSessionManager freshVaultSession = VaultSessionManager(
      recoveryService: VaultRecoveryService(),
      deviceKeyStore: DeviceVaultKeyStore(
        keyValueStore: _MemorySecureKeyValueStore(),
      ),
    );
    final VaultDatabaseSession freshDatabaseSession = VaultDatabaseSession(
      databaseFile: File(freshDirectory.path + '/journal.db'),
      vaultSession: freshVaultSession,
    );

    try {
      await freshDatabaseSession.unlockWithRecovery(
        envelope: recoveryEnvelope,
        recoveryPassphrase: passphrase,
      );
      final EncryptedJournalBackupService freshBackupService =
          EncryptedJournalBackupService(
            databaseSession: freshDatabaseSession,
            vaultSession: freshVaultSession,
          );

      final summary = await freshBackupService.restoreFromFile(
        sourcePath: backupFile.path,
      );
      expect(summary.entryCount, 1);

      final freshRepository = EncryptedJournalRepository(
        databaseSession: freshDatabaseSession,
        vaultSession: freshVaultSession,
      );
      final restoredEntries = await freshRepository.listEntries();
      expect(restoredEntries, hasLength(1));
      expect(restoredEntries.single.title, 'Portable journal title');
      expect(
        restoredEntries.single.body,
        'This entry must survive a clean-device restore.',
      );
    } finally {
      if (freshDatabaseSession.isOpen || freshVaultSession.isUnlocked) {
        await freshDatabaseSession.lock();
      }
      await freshDirectory.delete(recursive: true);
    }
  });
  test('rejects a modified authentication tag without changing local data',
      () async {
    await repository.createEntry(
      title: 'Existing local title',
      body: 'Existing local body',
    );
    await backupService.exportToFile(destinationPath: backupFile.path);

    final Map<String, dynamic> envelope =
        jsonDecode(await backupFile.readAsString()) as Map<String, dynamic>;
    final String mac = envelope['mac'] as String;
    envelope['mac'] = mac.substring(0, mac.length - 1) +
        (mac.endsWith('A') ? 'B' : 'A');
    await backupFile.writeAsString(jsonEncode(envelope), flush: true);

    await expectLater(
      backupService.restoreFromFile(sourcePath: backupFile.path),
      throwsA(isA<FormatException>()),
    );

    final entries = await repository.listEntries();
    expect(entries, hasLength(1));
    expect(entries.single.title, 'Existing local title');
  });

  test('refuses a backup belonging to another vault', () async {
    await repository.createEntry(
      title: 'Keep this journal',
      body: 'A different vault must not overwrite this data.',
    );

    final Directory foreignDirectory = await Directory.systemTemp.createTemp(
      'dayfold-foreign-backup-',
    );
    final File foreignDatabaseFile = File(foreignDirectory.path + '/journal.db');
    final File foreignBackupFile = File(foreignDirectory.path + '/foreign.dayfold-backup');
    final VaultSessionManager foreignVaultSession = VaultSessionManager(
      recoveryService: VaultRecoveryService(),
      deviceKeyStore: DeviceVaultKeyStore(
        keyValueStore: _MemorySecureKeyValueStore(),
      ),
    );
    final VaultDatabaseSession foreignDatabaseSession = VaultDatabaseSession(
      databaseFile: foreignDatabaseFile,
      vaultSession: foreignVaultSession,
    );

    try {
      await foreignVaultSession.createVault(
        vaultId: 'another_backup_test_vault',
        recoveryPassphrase: 'a different backup recovery phrase',
      );
      await foreignDatabaseSession.openForActiveVault();
      final EncryptedJournalRepository foreignRepository =
          EncryptedJournalRepository(
            databaseSession: foreignDatabaseSession,
            vaultSession: foreignVaultSession,
          );
      final EncryptedJournalBackupService foreignBackupService =
          EncryptedJournalBackupService(
            databaseSession: foreignDatabaseSession,
            vaultSession: foreignVaultSession,
          );
      await foreignRepository.createEntry(
        title: 'Foreign title',
        body: 'This belongs to another vault.',
      );
      await foreignBackupService.exportToFile(
        destinationPath: foreignBackupFile.path,
      );

      await expectLater(
        backupService.restoreFromFile(sourcePath: foreignBackupFile.path),
        throwsA(isA<FormatException>()),
      );

      final entries = await repository.listEntries();
      expect(entries, hasLength(1));
      expect(entries.single.title, 'Keep this journal');
    } finally {
      if (foreignDatabaseSession.isOpen || foreignVaultSession.isUnlocked) {
        await foreignDatabaseSession.lock();
      }
      await foreignDirectory.delete(recursive: true);
    }
  });
}

final class _MemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}
