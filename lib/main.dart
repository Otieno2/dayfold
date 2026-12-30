import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/dayfold_app.dart';
import 'core/vault/local_vault_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final LocalVaultController controller = LocalVaultController.production();
  unawaited(controller.initialize());
  runApp(
    ProviderScope(
      child: DayfoldApp(controller: controller),
    ),
  );
}
