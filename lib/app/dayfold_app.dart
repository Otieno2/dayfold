import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/vault/local_vault_controller.dart';
import '../features/today/presentation/today_screen.dart';
import 'theme/dayfold_theme.dart';

final class DayfoldApp extends StatelessWidget {
  const DayfoldApp({super.key, required this.controller});

  final LocalVaultController controller;

  late final GoRouter _router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) {
          return TodayScreen(controller: controller);
        },
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Dayfold',
      debugShowCheckedModeBanner: false,
      theme: DayfoldTheme.light,
      darkTheme: DayfoldTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
    );
  }
}
