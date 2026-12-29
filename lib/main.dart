import 'package:flutter/widgets.dart' show WidgetsFlutterBinding, runApp;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/dayfold_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: DayfoldApp()));
}
