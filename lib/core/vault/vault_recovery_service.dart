import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// A portable, password-wrapped vault key.
///
/// This envelope contains no plaintext journal data or plaintext vault key.
/// It is safe to upload only after the user has confirmed their recovery
/// passphrase and understands that losing it can make the vault unrecoverable.
final class VaultRecoveryEnvelope {
  const VaultRecoveryEnvelope._({
    required this.vaultId,
    required this.salt,
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  static const int currentFormatVersion = 1;
  static const String supportedKdf = 'argon2id';
  static const String supportedCipher = 'xchacha20-poly1305';
  static const int memoryKiB = 19 * 1024;
  static const int iterations = 2;
  static const int parallelism = 1;
  static const int keyLength = 32;
  static const int saltLength = 16;
  static const int nonceLength = 24;
  static const int macLength = 16;

  final String vaultId;
  final List<int> salt;
  final List<int> nonce;
  final List<int> cipherText;
  final List<int> mac;

  Map<String, Object?> toJson() => <String, Object?>{
    'formatVersion': currentFormatVersion,
    'vaultId': vaultId,
    'kdf': supportedKdf,
    'kdfMemoryKiB': memoryKiB,
    'kdfIterations': iterations,
    'kdfParallelism': parallelism,
    'cipher': supportedCipher,
    'salt': _encode(salt),
    'nonce': _encode(nonce),
    'cipherText': _encode(cipherText),
    'mac': _encode(mac),
  };

  /// Parses an untrusted envelope and rejects unknown algorithms or KDF costs.
  ///
  /// The KDF parameters are deliberately pinned for format v1. Accepting
  /// arbitrary remote values here could let a malicious envelope request
  /// excessive memory or CPU before the passphrase is checked.
  factory VaultRecoveryEnvelope.fromJson(Map<String, Object?> json) {
    if (json['formatVersion'] != currentFormatVersion) {
      throw const FormatException('Unsupported recovery-envelope version.');
    }

    final Object? rawVaultId = json['vaultId'];
    if (rawVaultId is! String || !_isValidVaultId(rawVaultId)) {
      throw const FormatException('Invalid vault identifier.');
    }

    if (json['kdf'] != supportedKdf ||
        json['kdfMemoryKiB'] != memoryKiB ||
        json['kdfIterations'] != iterations ||
        json['kdfParallelism'] != parallelism ||
        json['cipher'] != supportedCipher) {
      throw const FormatException('Unsupported recovery-envelope parameters.');
    }

    final List<int> salt = _decode(
      json['salt'],
      field: 'salt',
      expectedLength: saltLength,
    );
    final List<int> nonce = _decode(
      json['nonce'],
      field: 'nonce',
      expectedLength: nonceLength,
    );
    final List<int> cipherText = _decode(
      json['cipherText'],
      field: 'cipherText',
      expectedLength: keyLength,
    );
    final List<int> mac = _decode(
      json['mac'],
      field: 'mac',
      expectedLength: macLength,
    );

    return VaultRecoveryEnvelope._(
      vaultId: rawVaultId,
      salt: List<int>.unmodifiable(salt),
      nonce: List<int>.unmodifiable(nonce),
      cipherText: List<int>.unmodifiable(cipherText),
      mac: List<int>.unmodifiable(mac),
    );
  }

  static bool _isValidVaultId(String value) =>
      RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(value);

  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static List<int> _decode(
    Object? raw, {
    required String field,
    required int expectedLength,
  }) {
    if (raw is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(raw)) {
      throw FormatException('Invalid $field encoding.');
    }

    try {
      final List<int> bytes = base64Url.decode(base64Url.normalize(raw));
      if (bytes.length != expectedLength || _encode(bytes) != raw) {
        throw FormatException('Invalid $field length or encoding.');
      }
      return Uint8List.fromList(bytes);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw FormatException('Invalid $field encoding.');
    }
  }
}

/// Creates and restores Dayfold v1 recovery envelopes.
///
/// The master vault key is random. A recovery passphrase derives a wrapping key
/// using Argon2id, then XChaCha20-Poly1305 encrypts the master key. The
/// passphrase is never stored in this class or in the returned envelope.
final class VaultRecoveryService {
  VaultRecoveryService({Xchacha20? cipher})
    : _cipher = cipher ?? Xchacha20.poly1305Aead();

  static const int _masterKeyLength = VaultRecoveryEnvelope.keyLength;
  static const int _minimumPassphraseRunes = 12;
  static const int _maximumPassphraseBytes = 1024;

  static const Set<String> _supportedPurposes = <String>{
    'database',
    'entries',
    'attachments',
    'backups',
  };

  static const List<int> _hkdfSalt = <int>[
    0x44,
    0x61,
    0x79,
    0x66,
    0x6f,
    0x6c,
    0x64,
    0x2d,
    0x48,
    0x4b,
    0x44,
    0x46,
    0x2d,
    0x76,
    0x31,
  ];

  final Xchacha20 _cipher;

  /// Generates a new uniformly random 256-bit master vault key.
  Future<Uint8List> createVaultKey() async {
    final SecretKey secretKey = await _cipher.newSecretKey();
    final List<int> bytes = await secretKey.extractBytes();
    if (bytes.length != _masterKeyLength) {
      throw StateError('The cryptography provider returned an invalid key.');
    }
    return Uint8List.fromList(bytes);
  }

  /// Wraps an existing 32-byte master key for portable recovery.
  Future<VaultRecoveryEnvelope> createRecoveryEnvelope({
    required String vaultId,
    required List<int> vaultKey,
    required String recoveryPassphrase,
  }) async {
    _validateVaultId(vaultId);
    _validateVaultKey(vaultKey);
    final List<int> passphraseBytes = _validatePassphrase(recoveryPassphrase);

    final List<int> salt = _secureRandomBytes(VaultRecoveryEnvelope.saltLength);
    final List<int> context = _recoveryContext(vaultId);
    final SecretKey wrappingKey = await _deriveWrappingKey(
      passphraseBytes: passphraseBytes,
      salt: salt,
      context: context,
    );

    final SecretBox box = await _cipher.encrypt(
      vaultKey,
      secretKey: wrappingKey,
      aad: context,
    );

    return VaultRecoveryEnvelope._(
      vaultId: vaultId,
      salt: List<int>.unmodifiable(salt),
      nonce: List<int>.unmodifiable(box.nonce),
      cipherText: List<int>.unmodifiable(box.cipherText),
      mac: List<int>.unmodifiable(box.mac.bytes),
    );
  }

  /// Recovers the master vault key or fails authentication.
  Future<Uint8List> recoverVaultKey({
    required VaultRecoveryEnvelope envelope,
    required String recoveryPassphrase,
  }) async {
    final List<int> passphraseBytes = _validatePassphrase(recoveryPassphrase);
    final List<int> context = _recoveryContext(envelope.vaultId);
    final SecretKey wrappingKey = await _deriveWrappingKey(
      passphraseBytes: passphraseBytes,
      salt: envelope.salt,
      context: context,
    );

    final SecretBox box = SecretBox(
      envelope.cipherText,
      nonce: envelope.nonce,
      mac: Mac(envelope.mac),
    );
    final List<int> clearText = await _cipher.decrypt(
      box,
      secretKey: wrappingKey,
      aad: context,
    );

    if (clearText.length != _masterKeyLength) {
      throw const FormatException('Recovered vault key has an invalid length.');
    }

    return Uint8List.fromList(clearText);
  }

  /// Derives a key for one Dayfold subsystem without reusing the master key.
  ///
  /// Purpose strings are allow-listed to prevent accidental cross-protocol
  /// key reuse. The same vault and purpose always derive the same key.
  Future<Uint8List> derivePurposeKey({
    required List<int> vaultKey,
    required String vaultId,
    required String purpose,
  }) async {
    _validateVaultKey(vaultKey);
    _validateVaultId(vaultId);
    if (!_supportedPurposes.contains(purpose)) {
      throw ArgumentError.value(purpose, 'purpose', 'Unsupported key purpose.');
    }

    final Hkdf hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: _masterKeyLength);
    final SecretKey derivedKey = await hkdf.deriveKey(
      secretKey: SecretKey(vaultKey),
      nonce: _hkdfSalt,
      info: utf8.encode('dayfold:$vaultId:$purpose:v1'),
    );
    return Uint8List.fromList(await derivedKey.extractBytes());
  }

  Future<SecretKey> _deriveWrappingKey({
    required List<int> passphraseBytes,
    required List<int> salt,
    required List<int> context,
  }) {
    final Argon2id argon2id = Argon2id(
      memory: VaultRecoveryEnvelope.memoryKiB,
      iterations: VaultRecoveryEnvelope.iterations,
      parallelism: VaultRecoveryEnvelope.parallelism,
      hashLength: _masterKeyLength,
    );

    return argon2id.deriveKey(
      secretKey: SecretKey(passphraseBytes),
      nonce: salt,
      associatedData: context,
    );
  }

  static List<int> _recoveryContext(String vaultId) =>
      utf8.encode('dayfold:vault-recovery:v1:$vaultId');

  static void _validateVaultId(String vaultId) {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(vaultId)) {
      throw ArgumentError.value(
        vaultId,
        'vaultId',
        'Invalid vault identifier.',
      );
    }
  }

  static void _validateVaultKey(List<int> vaultKey) {
    if (vaultKey.length != _masterKeyLength ||
        vaultKey.any((int value) => value < 0 || value > 255)) {
      throw ArgumentError.value(
        vaultKey.length,
        'vaultKey',
        'Expected exactly 32 bytes.',
      );
    }
  }

  static List<int> _validatePassphrase(String passphrase) {
    final int runeCount = passphrase.runes.length;
    final List<int> bytes = utf8.encode(passphrase);
    if (runeCount < _minimumPassphraseRunes ||
        bytes.length > _maximumPassphraseBytes) {
      throw ArgumentError.value(
        passphrase.length,
        'recoveryPassphrase',
        'Use at least 12 characters and no more than 1024 UTF-8 bytes.',
      );
    }
    return bytes;
  }

  static List<int> _secureRandomBytes(int length) {
    final math.Random random = math.Random.secure();
    return List<int>.generate(
      length,
      (_) => random.nextInt(256),
      growable: false,
    );
  }
}
