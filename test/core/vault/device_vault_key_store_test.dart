import 'dart:convert';

import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeviceVaultKeyStore', () {
    late _MemorySecureKeyValueStore backend;
    late DeviceVaultKeyStore store;

    setUp(() {
      backend = _MemorySecureKeyValueStore();
      store = DeviceVaultKeyStore(keyValueStore: backend);
    });

    test('stores and restores a 32-byte master key', () async {
      final List<int> masterKey = List<int>.generate(
        DeviceVaultKeyStore.masterKeyLength,
        (int index) => index + 1,
      );

      await store.writeMasterKey(vaultId: 'vault_001', masterKey: masterKey);

      final restored = await store.readMasterKey(vaultId: 'vault_001');

      expect(restored, orderedEquals(masterKey));
      expect(restored, isNotNull);
    });

    test('keeps keys for different vaults isolated', () async {
      final List<int> firstKey = List<int>.filled(32, 0x11);
      final List<int> secondKey = List<int>.filled(32, 0x22);

      await store.writeMasterKey(vaultId: 'vault_one', masterKey: firstKey);
      await store.writeMasterKey(vaultId: 'vault_two', masterKey: secondKey);

      expect(
        await store.readMasterKey(vaultId: 'vault_one'),
        orderedEquals(firstKey),
      );
      expect(
        await store.readMasterKey(vaultId: 'vault_two'),
        orderedEquals(secondKey),
      );
    });

    test('returns null when the device has no key for the vault', () async {
      expect(await store.readMasterKey(vaultId: 'not_on_this_device'), isNull);
    });

    test('deletes only the selected vault key', () async {
      await store.writeMasterKey(
        vaultId: 'vault_one',
        masterKey: List<int>.filled(32, 0x31),
      );
      await store.writeMasterKey(
        vaultId: 'vault_two',
        masterKey: List<int>.filled(32, 0x32),
      );

      await store.deleteMasterKey(vaultId: 'vault_one');

      expect(await store.readMasterKey(vaultId: 'vault_one'), isNull);
      expect(
        await store.readMasterKey(vaultId: 'vault_two'),
        orderedEquals(List<int>.filled(32, 0x32)),
      );
    });

    test('rejects master keys that are not exactly 32 bytes', () async {
      await expectLater(
        store.writeMasterKey(
          vaultId: 'vault_001',
          masterKey: List<int>.filled(31, 0x41),
        ),
        throwsArgumentError,
      );
      expect(backend.values, isEmpty);
    });

    test('rejects byte values outside the valid range', () async {
      final List<int> invalidKey = List<int>.filled(32, 0x42)..[7] = 256;

      await expectLater(
        store.writeMasterKey(vaultId: 'vault_001', masterKey: invalidKey),
        throwsArgumentError,
      );
      expect(backend.values, isEmpty);
    });

    test('rejects invalid vault identifiers before touching storage', () async {
      await expectLater(
        store.readMasterKey(vaultId: '../another-vault'),
        throwsArgumentError,
      );
      expect(backend.values, isEmpty);
    });

    test(
      'fails closed when the stored value is not canonical base64url',
      () async {
        backend.values['dayfold.vault.master-key.v1.vault_001'] = 'not base64!';

        await expectLater(
          store.readMasterKey(vaultId: 'vault_001'),
          throwsFormatException,
        );
      },
    );

    test('fails closed when the stored key has the wrong length', () async {
      backend.values['dayfold.vault.master-key.v1.vault_001'] = base64Url
          .encode(List<int>.filled(31, 0x51))
          .replaceAll('=', '');

      await expectLater(
        store.readMasterKey(vaultId: 'vault_001'),
        throwsFormatException,
      );
    });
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
