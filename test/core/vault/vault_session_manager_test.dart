import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:dayfold/core/vault/vault_recovery_service.dart';
import 'package:dayfold/core/vault/vault_session_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const String vaultId = 'vault_session_test_001';
  const String passphrase = 'a sufficiently long recovery phrase';

  late VaultRecoveryService recoveryService;
  late _MemorySecureKeyValueStore backend;
  late DeviceVaultKeyStore deviceKeyStore;
  late VaultSessionManager manager;

  setUp(() {
    recoveryService = VaultRecoveryService();
    backend = _MemorySecureKeyValueStore();
    deviceKeyStore = DeviceVaultKeyStore(keyValueStore: backend);
    manager = VaultSessionManager(
      recoveryService: recoveryService,
      deviceKeyStore: deviceKeyStore,
    );
  });

  test('creates a recoverable vault and activates its session', () async {
    final envelope = await manager.createVault(
      vaultId: vaultId,
      recoveryPassphrase: passphrase,
    );

    expect(manager.isUnlocked, isTrue);
    expect(manager.activeVaultId, vaultId);
    expect(envelope.vaultId, vaultId);
    expect(await deviceKeyStore.readMasterKey(vaultId: vaultId), isNotNull);

    final databaseKey = await manager.derivePurposeKey(purpose: 'database');
    expect(databaseKey, hasLength(32));
    databaseKey.fillRange(0, databaseKey.length, 0);
  });

  test('reopens an existing vault from this device after locking', () async {
    await manager.createVault(vaultId: vaultId, recoveryPassphrase: passphrase);
    final expectedDatabaseKey = await manager.derivePurposeKey(
      purpose: 'database',
    );
    manager.lock();

    expect(manager.isUnlocked, isFalse);
    expect(manager.activeVaultId, isNull);
    await expectLater(
      manager.derivePurposeKey(purpose: 'database'),
      throwsStateError,
    );

    final reopenedManager = VaultSessionManager(
      recoveryService: recoveryService,
      deviceKeyStore: deviceKeyStore,
    );
    expect(await reopenedManager.unlockWithDeviceKey(vaultId: vaultId), isTrue);
    expect(reopenedManager.isUnlocked, isTrue);
    expect(reopenedManager.activeVaultId, vaultId);

    final reopenedDatabaseKey = await reopenedManager.derivePurposeKey(
      purpose: 'database',
    );
    expect(reopenedDatabaseKey, orderedEquals(expectedDatabaseKey));

    expectedDatabaseKey.fillRange(0, expectedDatabaseKey.length, 0);
    reopenedDatabaseKey.fillRange(0, reopenedDatabaseKey.length, 0);
    manager.lock();
    reopenedManager.lock();
  });

  test(
    'restores a vault on a fresh installation from its recovery envelope',
    () async {
      final envelope = await manager.createVault(
        vaultId: vaultId,
        recoveryPassphrase: passphrase,
      );
      final expectedEntriesKey = await manager.derivePurposeKey(
        purpose: 'entries',
      );
      manager.lock();

      final freshDeviceStore = DeviceVaultKeyStore(
        keyValueStore: _MemorySecureKeyValueStore(),
      );
      final freshInstall = VaultSessionManager(
        recoveryService: recoveryService,
        deviceKeyStore: freshDeviceStore,
      );

      await freshInstall.unlockWithRecovery(
        envelope: VaultRecoveryEnvelope.fromJson(envelope.toJson()),
        recoveryPassphrase: passphrase,
      );

      expect(freshInstall.isUnlocked, isTrue);
      expect(freshInstall.activeVaultId, vaultId);
      final restoredEntriesKey = await freshInstall.derivePurposeKey(
        purpose: 'entries',
      );
      expect(restoredEntriesKey, orderedEquals(expectedEntriesKey));
      expect(await freshDeviceStore.readMasterKey(vaultId: vaultId), isNotNull);

      expectedEntriesKey.fillRange(0, expectedEntriesKey.length, 0);
      restoredEntriesKey.fillRange(0, restoredEntriesKey.length, 0);
      freshInstall.lock();
    },
  );

  test('reports a missing device key without opening a session', () async {
    expect(await manager.unlockWithDeviceKey(vaultId: vaultId), isFalse);
    expect(manager.isUnlocked, isFalse);
    expect(manager.activeVaultId, isNull);
  });

  test('wrong recovery passphrase does not store a key or unlock', () async {
    final envelope = await manager.createVault(
      vaultId: vaultId,
      recoveryPassphrase: passphrase,
    );
    manager.lock();

    final emptyStore = DeviceVaultKeyStore(
      keyValueStore: _MemorySecureKeyValueStore(),
    );
    final freshInstall = VaultSessionManager(
      recoveryService: recoveryService,
      deviceKeyStore: emptyStore,
    );

    await expectLater(
      freshInstall.unlockWithRecovery(
        envelope: VaultRecoveryEnvelope.fromJson(envelope.toJson()),
        recoveryPassphrase: 'a different recovery phrase',
      ),
      throwsA(anything),
    );

    expect(freshInstall.isUnlocked, isFalse);
    expect(await emptyStore.readMasterKey(vaultId: vaultId), isNull);
  });

  test(
    'does not silently replace a device key when creating a vault',
    () async {
      await manager.createVault(
        vaultId: vaultId,
        recoveryPassphrase: passphrase,
      );
      manager.lock();

      final replacementManager = VaultSessionManager(
        recoveryService: recoveryService,
        deviceKeyStore: deviceKeyStore,
      );

      await expectLater(
        replacementManager.createVault(
          vaultId: vaultId,
          recoveryPassphrase: passphrase,
        ),
        throwsStateError,
      );
      expect(replacementManager.isUnlocked, isFalse);
      expect(
        await replacementManager.unlockWithDeviceKey(vaultId: vaultId),
        isTrue,
      );
    },
  );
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
