import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dayfold/core/database/dayfold_database.dart';
import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:dayfold/core/vault/vault_database_session.dart';
import 'package:dayfold/core/vault/vault_recovery_service.dart';
import 'package:dayfold/core/vault/vault_session_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const String vaultId = 'vault_database_session_001';
  const String passphrase = 'a sufficiently long recovery phrase';

  late Directory tempDirectory;
  late File databaseFile;
  late VaultRecoveryService recoveryService;
  late _MemorySecureKeyValueStore backend;
  late DeviceVaultKeyStore deviceKeyStore;
  late VaultSessionManager vaultSession;
  late VaultDatabaseSession databaseSession;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'dayfold-vault-database-session-',
    );
    databaseFile = File('${tempDirectory.path}/dayfold.db');
    recoveryService = VaultRecoveryService();
    backend = _MemorySecureKeyValueStore();
    deviceKeyStore = DeviceVaultKeyStore(keyValueStore: backend);
    vaultSession = VaultSessionManager(
      recoveryService: recoveryService,
      deviceKeyStore: deviceKeyStore,
    );
    databaseSession = VaultDatabaseSession(
      databaseFile: databaseFile,
      vaultSession: vaultSession,
    );
  });

  tearDown(() async {
    if (vaultSession.isUnlocked || databaseSession.isOpen) {
      await databaseSession.lock();
    }
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test(
    'opens, closes and reopens the encrypted database from device key',
    () async {
      final envelope = await vaultSession.createVault(
        vaultId: vaultId,
        recoveryPassphrase: passphrase,
      );

      // The recovery envelope remains available to the caller before the
      // database is opened; the caller is responsible for saving it safely.
      expect(envelope.vaultId, vaultId);
      await databaseSession.openForActiveVault();
      expect(databaseSession.isOpen, isTrue);

      await databaseSession.database
          .into(databaseSession.database.journalEntries)
          .insert(
            JournalEntriesCompanion.insert(
              id: 'session-entry-001',
              encryptedPayload: Uint8List.fromList(<int>[0x31, 0x32, 0x33]),
              createdAt: DateTime.utc(2026, 12, 30),
              updatedAt: DateTime.utc(2026, 12, 30),
            ),
          );

      final firstRead = await databaseSession.database
          .select(databaseSession.database.journalEntries)
          .get();
      expect(firstRead, hasLength(1));
      expect(firstRead.single.id, 'session-entry-001');

      await databaseSession.lock();
      expect(databaseSession.isOpen, isFalse);
      expect(vaultSession.isUnlocked, isFalse);
      expect(vaultSession.activeVaultId, isNull);
      expect(() => databaseSession.database, throwsStateError);

      expect(
        await databaseSession.unlockWithDeviceKey(vaultId: vaultId),
        isTrue,
      );
      expect(databaseSession.isOpen, isTrue);
      expect(vaultSession.isUnlocked, isTrue);

      final secondRead = await databaseSession.database
          .select(databaseSession.database.journalEntries)
          .get();
      expect(secondRead, hasLength(1));
      expect(secondRead.single.id, 'session-entry-001');

      await databaseSession.lock();
    },
  );

  test(
    'opens the existing database after recovery on a clean installation',
    () async {
      final envelope = await vaultSession.createVault(
        vaultId: vaultId,
        recoveryPassphrase: passphrase,
      );
      await databaseSession.openForActiveVault();

      await databaseSession.database
          .into(databaseSession.database.journalEntries)
          .insert(
            JournalEntriesCompanion.insert(
              id: 'session-entry-recovery',
              encryptedPayload: Uint8List.fromList(<int>[0x41, 0x42, 0x43]),
              createdAt: DateTime.utc(2026, 12, 30),
              updatedAt: DateTime.utc(2026, 12, 30),
            ),
          );
      await databaseSession.lock();

      final freshBackend = _MemorySecureKeyValueStore();
      final freshSessionManager = VaultSessionManager(
        recoveryService: recoveryService,
        deviceKeyStore: DeviceVaultKeyStore(keyValueStore: freshBackend),
      );
      final freshDatabaseSession = VaultDatabaseSession(
        databaseFile: databaseFile,
        vaultSession: freshSessionManager,
      );

      await freshDatabaseSession.unlockWithRecovery(
        envelope: VaultRecoveryEnvelope.fromJson(envelope.toJson()),
        recoveryPassphrase: passphrase,
      );

      final restoredRows = await freshDatabaseSession.database
          .select(freshDatabaseSession.database.journalEntries)
          .get();
      expect(restoredRows, hasLength(1));
      expect(restoredRows.single.id, 'session-entry-recovery');
      expect(freshSessionManager.isUnlocked, isTrue);

      await freshDatabaseSession.lock();
    },
  );

  test(
    'fails closed and locks the vault when the database key is wrong',
    () async {
      final String unrelatedDatabaseKey = base64Url
          .encode(List<int>.filled(32, 0x6a))
          .replaceAll('=', '');
      final DayfoldDatabase unrelatedDatabase = DayfoldDatabase(
        file: databaseFile,
        databaseKey: unrelatedDatabaseKey,
      );
      await unrelatedDatabase
          .into(unrelatedDatabase.journalEntries)
          .insert(
            JournalEntriesCompanion.insert(
              id: 'unrelated-entry',
              encryptedPayload: Uint8List.fromList(<int>[1, 2, 3]),
              createdAt: DateTime.utc(2026, 12, 30),
              updatedAt: DateTime.utc(2026, 12, 30),
            ),
          );
      await unrelatedDatabase.close();

      await vaultSession.createVault(
        vaultId: vaultId,
        recoveryPassphrase: passphrase,
      );

      await expectLater(
        databaseSession.openForActiveVault(),
        throwsA(anything),
      );

      expect(databaseSession.isOpen, isFalse);
      expect(vaultSession.isUnlocked, isFalse);
      expect(vaultSession.activeVaultId, isNull);
    },
  );

  test('does not open a session when the device key is absent', () async {
    expect(
      await databaseSession.unlockWithDeviceKey(vaultId: vaultId),
      isFalse,
    );
    expect(databaseSession.isOpen, isFalse);
    expect(vaultSession.isUnlocked, isFalse);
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
