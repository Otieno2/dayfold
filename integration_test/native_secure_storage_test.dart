import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:dayfold/core/vault/vault_recovery_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native secure storage writes, restores, isolates and deletes vault keys',
    (WidgetTester _) async {
      final String runId = DateTime.now().microsecondsSinceEpoch.toString();
      final String firstVaultId = 'native_ci_first_$runId';
      final String secondVaultId = 'native_ci_second_$runId';

      final VaultRecoveryService recoveryService = VaultRecoveryService();
      final firstMasterKey = await recoveryService.createVaultKey();
      final secondMasterKey = await recoveryService.createVaultKey();

      final DeviceVaultKeyStore writer = DeviceVaultKeyStore(
        keyValueStore: FlutterSecureKeyValueStore(),
      );
      // A second adapter instance reads values back through the native
      // platform implementation rather than through the writer's object.
      final DeviceVaultKeyStore reader = DeviceVaultKeyStore(
        keyValueStore: FlutterSecureKeyValueStore(),
      );

      try {
        expect(
          await reader.readMasterKey(vaultId: firstVaultId),
          isNull,
        );

        await writer.writeMasterKey(
          vaultId: firstVaultId,
          masterKey: firstMasterKey,
        );
        await writer.writeMasterKey(
          vaultId: secondVaultId,
          masterKey: secondMasterKey,
        );

        final firstRestored = await reader.readMasterKey(
          vaultId: firstVaultId,
        );
        final secondRestored = await reader.readMasterKey(
          vaultId: secondVaultId,
        );

        expect(firstRestored, orderedEquals(firstMasterKey));
        expect(secondRestored, orderedEquals(secondMasterKey));

        if (firstRestored != null) {
          firstRestored.fillRange(0, firstRestored.length, 0);
        }
        if (secondRestored != null) {
          secondRestored.fillRange(0, secondRestored.length, 0);
        }

        await reader.deleteMasterKey(vaultId: firstVaultId);

        expect(
          await writer.readMasterKey(vaultId: firstVaultId),
          isNull,
        );
        expect(
          await reader.readMasterKey(vaultId: secondVaultId),
          orderedEquals(secondMasterKey),
        );
      } finally {
        // Remove only the uniquely-namespaced test records. Never use
        // deleteAll(), which could erase unrelated credentials on the runner.
        await writer.deleteMasterKey(vaultId: firstVaultId);
        await writer.deleteMasterKey(vaultId: secondVaultId);
        firstMasterKey.fillRange(0, firstMasterKey.length, 0);
        secondMasterKey.fillRange(0, secondMasterKey.length, 0);
      }
    },
  );
}
