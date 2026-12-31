import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/vault/local_vault_controller.dart';
import '../features/today/presentation/today_screen.dart';
import 'theme/dayfold_theme.dart';

final class DayfoldApp extends StatefulWidget {
  const DayfoldApp({super.key, required this.controller});

  final LocalVaultController controller;

  @override
  State<DayfoldApp> createState() => _DayfoldAppState();
}

final class _DayfoldAppState extends State<DayfoldApp> {
  late final GoRouter _router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) {
          return TodayScreen(controller: widget.controller);
        },
      ),
    ],
  );

  @override
  void initState() {
    super.initState();

    // Wait until the first frame is mounted before invoking platform plugins.
    // This ensures the Linux/desktop runner and widget tree are ready before
    // path_provider or secure-storage channels are used.
    if (widget.controller.status == LocalVaultStatus.initializing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(widget.controller.initialize());
      });
    }
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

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
