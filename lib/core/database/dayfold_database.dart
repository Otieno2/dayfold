import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'dayfold_database.g.dart';

/// Journal records store authenticated ciphertext, never plaintext entry text.
///
/// The database key must be a 32-byte purpose-derived key encoded as unpadded
/// base64url (43 characters). It must be obtained from the vault/key manager;
/// this class must not generate, persist or log key material.
class JournalEntries extends Table {
  TextColumn get id => text()();

  BlobColumn get encryptedPayload => blob()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  IntColumn get revision => integer().withDefault(const Constant(1))();

  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => <Column>{id};
}

@DriftDatabase(tables: <Type>[JournalEntries])
final class DayfoldDatabase extends _$DayfoldDatabase {
  DayfoldDatabase({
    required File file,
    required String databaseKey,
  }) : super(_openEncryptedExecutor(file, databaseKey));

  @override
  int get schemaVersion => 1;
}

QueryExecutor _openEncryptedExecutor(File file, String databaseKey) {
  // Restrict the interpolated PRAGMA value to a fixed, SQL-safe base64url
  // representation. Arbitrary strings and passphrases are not accepted here.
  if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(databaseKey)) {
    throw ArgumentError.value(
      databaseKey,
      'databaseKey',
      'Expected an unpadded base64url encoding of 32 key bytes.',
    );
  }

  return NativeDatabase(
    file,
    setup: (database) {
      // Upstream SQLite does not expose this pragma. An empty result means the
      // encrypted SQLite3MultipleCiphers build is not active.
      if (database.select('PRAGMA cipher').isEmpty) {
        throw UnsupportedError(
          'Dayfold requires SQLite3MultipleCiphers. '
          'The encrypted SQLite build is unavailable.',
        );
      }

      // This is a purpose-derived random key, not a human password.
      database.execute("PRAGMA key = '$databaseKey'");

      // Force SQLite to read the schema now. A wrong key must fail during
      // connection setup, before Drift can expose any rows.
      database.select('SELECT COUNT(*) FROM sqlite_master');
    },
  );
}
