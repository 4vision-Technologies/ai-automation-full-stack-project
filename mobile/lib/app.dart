import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/models/models.dart';
import 'features/projects/new_project_screen.dart';
import 'features/shell/home_shell.dart';
import 'features/studio/studio_screen.dart';
import 'state/settings_provider.dart';
import 'state/studio_provider.dart';
import 'state/workspace_provider.dart';

/// Named routes used across the app.
abstract final class AppRoutes {
  static const String home = '/';
  static const String newProject = '/new';

  static String project(String id) => '/studio/${Uri.encodeComponent(id)}';
}

/// Arguments accepted by the studio route.
class StudioRouteArgs {
  const StudioRouteArgs(this.projectId, {this.step, this.autoAnalyzeUrl});

  final String projectId;
  final StudioStep? step;
  final String? autoAnalyzeUrl;
}

/// Root widget: wires the providers once and owns the route table.
class OrigynApp extends StatelessWidget {
  const OrigynApp({super.key, required this.settings});

  final SettingsProvider settings;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProxyProvider<SettingsProvider, WorkspaceProvider>(
          create: (_) => WorkspaceProvider(settings)..initialize(),
          update: (_, current, workspace) => (workspace ?? WorkspaceProvider(current))..syncWith(current),
        ),
        ChangeNotifierProxyProvider2<SettingsProvider, WorkspaceProvider, StudioProvider>(
          create: (context) => StudioProvider(context.read<SettingsProvider>(), context.read<WorkspaceProvider>()),
          update: (_, current, workspace, studio) =>
              (studio ?? StudioProvider(current, workspace))..sync(settings: current, workspace: workspace),
        ),
      ],
      child: MaterialApp(
        title: 'Origyn Studio',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        initialRoute: AppRoutes.home,
        onGenerateRoute: _onGenerateRoute,
      ),
    );
  }

  Route<dynamic> _onGenerateRoute(RouteSettings settings) {
    final name = settings.name ?? AppRoutes.home;
    final Widget page;
    if (name == AppRoutes.newProject) {
      final url = settings.arguments is String ? settings.arguments as String : '';
      page = NewProjectScreen(initialUrl: url);
    } else if (name.startsWith('/studio/')) {
      final args = settings.arguments is StudioRouteArgs ? settings.arguments as StudioRouteArgs : null;
      final id = args?.projectId ?? Uri.decodeComponent(name.substring('/studio/'.length));
      page = StudioScreen(
        projectId: id,
        requestedStep: args?.step,
        autoAnalyzeUrl: args?.autoAnalyzeUrl,
      );
    } else {
      page = const HomeShell();
    }
    return MaterialPageRoute<void>(builder: (_) => page, settings: settings);
  }
}
