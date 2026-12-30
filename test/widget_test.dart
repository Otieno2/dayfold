import 'dart:io';

import 'package:dayfold/app/dayfold_app.dart';
import 'package:dayfold/core/vault/device_vault_key_store.dart';
import 'package:dayfold/core/vault/local_vault_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalVaultController controller;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'dayfold-widget-test-',
    );
    controller = LocalVaultController(
      supportDirectoryProvider: () async => temporaryDirectory,
      secureKeyValueStore: _MemorySecureKeyValueStore(),
    );
    await controller.initialize();
  });

  tearDown(() async {
    controller.dispose();
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  testWidgets('shows working local vault setup instead of a static shell', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: DayfoldApp(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('A space that is yours.'), findsOneWidget);
    expect(find.text('Create my vault'), findsOneWidget);
    expect(find.text('Create a recovery passphrase'), findsOneWidget);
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
