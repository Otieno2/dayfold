import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal key-value port so vault code does not depend on a storage plugin.
abstract interface class SecureKeyValueStore {
  Future<String?> read({required String key});

  Future<void> write({required String key, required String value});

  Future<void> delete({required String key});
}

/// Production adapter for the operating-system-backed secure-storage plugin.
///
/// The plugin uses its platform implementation: Android's encrypted storage
/// backed by Android Keystore, Windows' protected credential/file mechanism,
/// and Linux Secret Service through libsecret. Linux requires a running
/// Secret Service provider; failures are deliberately allowed to propagate.
final class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  FlutterSecureKeyValueStore({FlutterSecureStorage? storage})
    : _storage = storage ?? FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

/// Stores a device-local copy of each vault's random 256-bit master key.
///
/// Values are base64url encoded only for transport through the plugin's
/// string API. Base64 is not encryption: confidentiality and integrity depend
/// on the configured platform secure-storage implementation. This class
/// never falls back to a plaintext file or shared preferences.
final class DeviceVaultKeyStore {
  DeviceVaultKeyStore({required SecureKeyValueStore storage})
    : _storage = storage;

  static const int masterKeyLength = 32;
  static const String _storageKeyPrefix = 'dayfold.vault.master-key.v1';

  static final RegExp _vaultIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  final SecureKeyValueStore _storage;

  /// Writes or replaces the device-protected copy for [vaultId].
  ///
  /// Callers should create a recovery envelope before saving a newly-created
  /// master key. The vault identifier must be an opaque, non-sensitive ID.
  Future<void> writeMasterKey({
    required String vaultId,
    required List<int> masterKey,
  }) async {
    _validateVaultId(vaultId);
    _validateMasterKey(masterKey);

    await _storage.write(
      key: _storageKey(vaultId),
      value: _encode(masterKey),
    );
  }

  /// Reads a device-protected master key.
  ///
  /// Returns null when this device has no stored key for the vault. Corrupted,
  /// non-canonical or wrong-length values fail closed with [FormatException].
  Future<Uint8List?> readMasterKey({required String vaultId}) async {
    _validateVaultId(vaultId);

    final String? storedValue = await _storage.read(key: _storageKey(vaultId));
    if (storedValue == null) {
      return null;
    }

    final List<int> decoded;
    try {
      decoded = base64Url.decode(base64Url.normalize(storedValue));
    } on FormatException {
      throw const FormatException(
        'The device-protected vault key is malformed.',
      );
    }

    if (decoded.length != masterKeyLength || _encode(decoded) != storedValue) {
      throw const FormatException(
        'The device-protected vault key has an invalid format or length.',
      );
    }

    return Uint8List.fromList(decoded);
  }

  /// Removes only this vault's device-local key; it does not delete vault data.
  Future<void> deleteMasterKey({required String vaultId}) async {
    _validateVaultId(vaultId);
    await _storage.delete(key: _storageKey(vaultId));
  }

  static String _storageKey(String vaultId) =>
      '$_storageKeyPrefix.$vaultId';

  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static void _validateVaultId(String vaultId) {
    if (!_vaultIdPattern.hasMatch(vaultId)) {
      throw ArgumentError.value(
        vaultId,
        'vaultId',
        'Expected an opaque identifier of 1 to 128 URL-safe characters.',
      );
    }
  }

  static void _validateMasterKey(List<int> masterKey) {
    if (masterKey.length != masterKeyLength ||
        masterKey.any((int byte) => byte < 0 || byte > 255)) {
      throw ArgumentError.value(
        masterKey.length,
        'masterKey',
        'Expected exactly 32 bytes.',
      );
    }
  }
}
