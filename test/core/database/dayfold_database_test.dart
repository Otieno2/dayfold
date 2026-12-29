import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dayfold/core/database/dayfold_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDirectory;
  late File databaseFile;

  // Fixed test-only key. Production keys must come from the vault key manager.
  final String databaseKey = base64Url
      .encode(List<int>.generate(32, (int index) => index + 1))
      .replaceAll('=', '');

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('dayfold-db-test-');
    databaseFile = File('${tempDirectory.path}/dayfold-test.db');
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('persists encrypted payloads across close and reopen', () async {
    final DateTime createdAt = DateTime.utc(2026, 12, 29, 12);
    const String plaintextSentinel = 'DAYFOLD_PRIVATE_DATABASE_SENTINEL_6e7a9c';
    final Uint8List payload = Uint8List.fromList(
      utf8.encode(plaintextSentinel),
    );

    final DayfoldDatabase first = DayfoldDatabase(
      file: databaseFile,
      databaseKey: databaseKey,
    );

    await first
        .into(first.journalEntries)
        .insert(
          JournalEntriesCompanion.insert(
            id: 'entry-test-001',
            encryptedPayload: payload,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );

    final firstRead = await first.select(first.journalEntries).get();
    expect(firstRead, hasLength(1));
    expect(firstRead.single.id, 'entry-test-001');
    expect(firstRead.single.encryptedPayload, orderedEquals(payload));

    await first.close();

    // The on-disk database must not expose SQLite's plaintext header or the
    // recognizable test payload after the connection has flushed and closed.
    final List<int> encryptedFileBytes = await databaseFile.readAsBytes();
    expect(encryptedFileBytes.length, greaterThan(16));
    expect(
      utf8.decode(encryptedFileBytes.take(16).toList(), allowMalformed: true),
      isNot('SQLite format 3\u0000'),
    );
    expect(
      utf8.decode(encryptedFileBytes, allowMalformed: true),
      isNot(contains(plaintextSentinel)),
    );

    final DayfoldDatabase reopened = DayfoldDatabase(
      file: databaseFile,
      databaseKey: databaseKey,
    );
    final secondRead = await reopened.select(reopened.journalEntries).get();

    expect(secondRead, hasLength(1));
    expect(secondRead.single.encryptedPayload, orderedEquals(payload));

    await reopened.close();
  });

  test('rejects malformed database keys before opening the database', () {
    expect(
      () => DayfoldDatabase(
        file: databaseFile,
        databaseKey: 'not-a-32-byte-base64url-key',
      ),
      throwsArgumentError,
    );
  });

  test('rejects a database opened with the wrong key', () async {
    final DayfoldDatabase first = DayfoldDatabase(
      file: databaseFile,
      databaseKey: databaseKey,
    );
    await first
        .into(first.journalEntries)
        .insert(
          JournalEntriesCompanion.insert(
            id: 'entry-test-002',
            encryptedPayload: Uint8List.fromList(<int>[1, 2, 3]),
            createdAt: DateTime.utc(2026, 12, 29),
            updatedAt: DateTime.utc(2026, 12, 29),
          ),
        );
    await first.close();

    final String wrongKey = base64Url
        .encode(List<int>.filled(32, 0x7f))
        .replaceAll('=', '');
    final DayfoldDatabase wrongKeyDatabase = DayfoldDatabase(
      file: databaseFile,
      databaseKey: wrongKey,
    );

    await expectLater(
      wrongKeyDatabase.select(wrongKeyDatabase.journalEntries).get(),
      throwsA(anything),
    );
    await wrongKeyDatabase.close();
  });
}
