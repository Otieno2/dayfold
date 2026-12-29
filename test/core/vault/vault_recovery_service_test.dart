import 'dart:convert';
import 'dart:typed_data';

import 'package:dayfold/core/vault/vault_recovery_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const String vaultId = 'vault_test_001';
  const String passphrase = 'a sufficiently long recovery phrase';

  late VaultRecoveryService service;
  late Uint8List vaultKey;

  setUp(() async {
    service = VaultRecoveryService();
    vaultKey = await service.createVaultKey();
  });

  test('creates and restores a vault key through a JSON envelope', () async {
    final VaultRecoveryEnvelope envelope = await service.createRecoveryEnvelope(
      vaultId: vaultId,
      vaultKey: vaultKey,
      recoveryPassphrase: passphrase,
    );

    final Map<String, Object?> decodedJson = Map<String, Object?>.from(
      jsonDecode(jsonEncode(envelope.toJson())) as Map,
    );
    final VaultRecoveryEnvelope parsed = VaultRecoveryEnvelope.fromJson(
      decodedJson,
    );

    final Uint8List recovered = await service.recoverVaultKey(
      envelope: parsed,
      recoveryPassphrase: passphrase,
    );

    expect(recovered, orderedEquals(vaultKey));
    expect(parsed.toJson()['formatVersion'], 1);
    expect(parsed.toJson()['cipher'], 'xchacha20-poly1305');
    expect(parsed.toJson()['kdf'], 'argon2id');
  });

  test('rejects an incorrect recovery passphrase', () async {
    final VaultRecoveryEnvelope envelope = await service.createRecoveryEnvelope(
      vaultId: vaultId,
      vaultKey: vaultKey,
      recoveryPassphrase: passphrase,
    );

    await expectLater(
      service.recoverVaultKey(
        envelope: envelope,
        recoveryPassphrase: 'a different recovery phrase',
      ),
      throwsA(anything),
    );
  });

  test('rejects tampered ciphertext', () async {
    final VaultRecoveryEnvelope envelope = await service.createRecoveryEnvelope(
      vaultId: vaultId,
      vaultKey: vaultKey,
      recoveryPassphrase: passphrase,
    );

    final Map<String, Object?> tampered = envelope.toJson();
    final List<int> cipherText = base64Url.decode(
      base64Url.normalize(tampered['cipherText']! as String),
    );
    cipherText[0] ^= 0x01;
    tampered['cipherText'] = base64Url.encode(cipherText).replaceAll('=', '');

    final VaultRecoveryEnvelope parsed = VaultRecoveryEnvelope.fromJson(
      tampered,
    );

    await expectLater(
      service.recoverVaultKey(envelope: parsed, recoveryPassphrase: passphrase),
      throwsA(anything),
    );
  });

  test(
    'rejects untrusted or unsupported KDF parameters before derivation',
    () async {
      final VaultRecoveryEnvelope envelope = await service
          .createRecoveryEnvelope(
            vaultId: vaultId,
            vaultKey: vaultKey,
            recoveryPassphrase: passphrase,
          );

      final Map<String, Object?> tampered = envelope.toJson()
        ..['kdfMemoryKiB'] = 1024;

      expect(
        () => VaultRecoveryEnvelope.fromJson(tampered),
        throwsFormatException,
      );
    },
  );

  test('derives independent keys for distinct purposes', () async {
    final Uint8List databaseKey = await service.derivePurposeKey(
      vaultKey: vaultKey,
      vaultId: vaultId,
      purpose: 'database',
    );
    final Uint8List attachmentKey = await service.derivePurposeKey(
      vaultKey: vaultKey,
      vaultId: vaultId,
      purpose: 'attachments',
    );

    expect(databaseKey, hasLength(32));
    expect(attachmentKey, hasLength(32));
    expect(databaseKey, isNot(orderedEquals(attachmentKey)));
  });

  test('binds recovery to the original vault identifier', () async {
    final VaultRecoveryEnvelope envelope = await service.createRecoveryEnvelope(
      vaultId: vaultId,
      vaultKey: vaultKey,
      recoveryPassphrase: passphrase,
    );

    final Map<String, Object?> wrongVaultJson = envelope.toJson()
      ..['vaultId'] = 'another_vault';

    final VaultRecoveryEnvelope wrongVault = VaultRecoveryEnvelope.fromJson(
      wrongVaultJson,
    );

    await expectLater(
      service.recoverVaultKey(
        envelope: wrongVault,
        recoveryPassphrase: passphrase,
      ),
      throwsA(anything),
    );
  });
}
