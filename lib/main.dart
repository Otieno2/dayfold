import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/dayfold_app.dart';
import 'core/vault/local_vault_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final LocalVaultController controller = LocalVaultController.production();

  // DayfoldApp starts vault initialization after its first frame, so the
  // desktop runner and platform-channel handlers are ready before use.
  runApp(ProviderScope(child: DayfoldApp(controller: controller)));
}
