import 'package:flutter/material.dart';
import 'controllers/app_workspace_controller.dart';
import 'repositories/api_workspace_repository.dart';
import 'repositories/sqlite_workspace_repository.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin_login_screen.dart';
import 'theme/sam_energy_theme.dart';

// عدّل هذا الرابط إلى رابط الخادم الفعلي (HTTPS)
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://admin-sam.onrender.com',
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SamAdminApp());
}

class SamAdminApp extends StatefulWidget {
  const SamAdminApp({super.key});

  @override
  State<SamAdminApp> createState() => _SamAdminAppState();
}

class _SamAdminAppState extends State<SamAdminApp> {
  late final ApiWorkspaceRepository _apiRepository;
  late final SqliteWorkspaceRepository _localRepository;
  late final AppWorkspaceController _controller;

  @override
  void initState() {
    super.initState();
    _apiRepository = ApiWorkspaceRepository(baseUrl: kApiBaseUrl);
    _localRepository = SqliteWorkspaceRepository();
    _controller = AppWorkspaceController(
      repository: _apiRepository,
      localFallbackRepository: _localRepository,
    );
  }

  void _handleLogout() {
    _apiRepository.authToken = null;
    _controller.setCurrentAdmin(null);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sam Energy Admin',
      debugShowCheckedModeBanner: false,
      theme: SamEnergyTheme.lightTheme,
      home: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final isAuthenticated = _controller.currentAdmin != null &&
              (_apiRepository.authToken?.isNotEmpty ?? false);

          if (!isAuthenticated) {
            return AdminLoginScreen(
              controller: _controller,
              apiRepository: _apiRepository,
              onLoginSuccess: () => setState(() {}),
            );
          }

          return AdminDashboardScreen(
            controller: _controller,
            onLogout: _handleLogout,
          );
        },
      ),
    );
  }
}

