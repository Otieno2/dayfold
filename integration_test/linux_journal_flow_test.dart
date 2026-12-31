import 'dart:io';

import 'package:dayfold/app/dayfold_app.dart';
import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:dayfold/core/vault/local_vault_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('writes, saves, locks, reopens and retrieves a journal entry', (
    WidgetTester tester,
  ) async {
    final Directory supportDirectory = await Directory.systemTemp.createTemp(
      'dayfold-linux-journal-flow-',
    );
    final _MemorySecureKeyValueStore secureStore = _MemorySecureKeyValueStore();
    LocalVaultController? controller;
    LocalVaultController? reopenedController;

    try {
      controller = _newController(supportDirectory, secureStore);
      await controller.initialize();
      expect(controller.status, LocalVaultStatus.needsSetup);

      await controller.createVault(
        recoveryPassphrase: 'test-only-recovery-passphrase',
      );
      await controller.exportRecoveryEnvelope(
        destinationPath:
            '${supportDirectory.path}/recovery/dayfold-recovery.json',
      );
      expect(controller.status, LocalVaultStatus.ready);

      await tester.pumpWidget(DayfoldApp(controller: controller));
      await tester.pumpAndSettle();
      expect(find.text('Your journal'), findsOneWidget);

      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      expect(find.text('New entry'), findsOneWidget);

      const String title = 'Linux saved entry 31c9';
      const String body = 'Written through the desktop editor and saved.';
      final Finder fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), title);
      await tester.enterText(fields.at(1), body);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);

      const String updatedTitle = 'Linux edited entry 8a04';
      const String updatedBody = 'Updated through the desktop editor.';
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      final Finder editFields = find.byType(TextField);
      await tester.enterText(editFields.at(0), updatedTitle);
      await tester.enterText(editFields.at(1), updatedBody);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.text(updatedTitle), findsOneWidget);
      expect(find.text(updatedBody), findsOneWidget);

      await controller.lock();
      expect(controller.status, LocalVaultStatus.locked);
      await controller.unlockWithDeviceKey();
      await tester.pumpAndSettle();
      expect(find.text(updatedTitle), findsOneWidget);
      expect(find.text(updatedBody), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await controller.lock();
      controller.dispose();
      controller = null;

      reopenedController = _newController(supportDirectory, secureStore);
      await reopenedController.initialize();
      expect(reopenedController.status, LocalVaultStatus.ready);
      final entries = await reopenedController.journalRepository.listEntries();
      expect(entries, hasLength(1));
      expect(entries.single.title, updatedTitle);
      expect(entries.single.body, updatedBody);

      await tester.pumpWidget(DayfoldApp(controller: reopenedController));
      await tester.pumpAndSettle();
      expect(find.text(updatedTitle), findsOneWidget);
      expect(find.text(updatedBody), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      if (reopenedController != null) {
        if (reopenedController.isReady) await reopenedController.lock();
        reopenedController.dispose();
      }
      if (controller != null) {
        if (controller.isReady) await controller.lock();
        controller.dispose();
      }
      await supportDirectory.delete(recursive: true);
    }
  });
}

LocalVaultController _newController(
  Directory supportDirectory,
  SecureKeyValueStore secureStore,
) {
  return LocalVaultController(
    supportDirectoryProvider: () async => supportDirectory,
    secureKeyValueStore: secureStore,
  );
}

final class _MemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<String?> read({required String key}) async => _values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    _values.remove(key);
  }
}
