import 'dart:convert';
import 'package:flutter/material.dart';
import 'controllers/app_workspace_controller.dart';
import 'models/admin_user_model.dart';
import 'repositories/api_workspace_repository.dart';
import 'repositories/sqlite_workspace_repository.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin_login_screen.dart';
import 'services/secure_token_storage.dart';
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
  late final SecureTokenStorage _tokenStorage;
  late final ApiWorkspaceRepository _apiRepository;
  late final SqliteWorkspaceRepository _localRepository;
  late final AppWorkspaceController _controller;
  bool _restoringSession = true;

  @override
  void initState() {
    super.initState();
    _tokenStorage = SecureTokenStorage();
    _apiRepository = ApiWorkspaceRepository(baseUrl: kApiBaseUrl);
    _localRepository = SqliteWorkspaceRepository();
    _controller = AppWorkspaceController(
      repository: _apiRepository,
      localFallbackRepository: _localRepository,
    );
    _restoreSavedSession();
  }

  Future<void> _restoreSavedSession() async {
    try {
      final savedToken = await _tokenStorage.readToken();
      final savedUserJson = await _tokenStorage.readUserJson();

      if (savedToken != null && savedToken.isNotEmpty) {
        _apiRepository.authToken = savedToken;

        if (savedUserJson != null && savedUserJson.isNotEmpty) {
          final decoded = jsonDecode(savedUserJson);
          if (decoded is Map<String, dynamic>) {
            final restoredUser = AdminUserModel(
              id: (decoded['id'] ?? '').toString(),
              name: (decoded['name'] ?? '').toString(),
              phoneOrEmail: (decoded['phoneOrEmail'] ?? '').toString(),
              role: (decoded['role'] ?? 'user').toString(),
              isActive: decoded['isActive'] != false,
              permissions: (decoded['permissions'] is List)
                  ? List<String>.from(
                      (decoded['permissions'] as List).map((e) => e.toString()),
                    )
                  : const [],
              storeId: decoded['storeId']?.toString(),
            );
            if (restoredUser.id.isNotEmpty) {
              _controller.setCurrentAdmin(restoredUser);
            }
          }
        }

        await _controller.loadFromDatabase();
      }
    } catch (_) {
      // تجاهل أخطاء الاستعادة حتى لا يتعطل فتح شاشة الدخول
    } finally {
      if (mounted) {
        setState(() => _restoringSession = false);
      }
    }
  }

  Future<void> _handleLoginSuccess() async {
    final token = _apiRepository.authToken?.trim();
    final admin = _controller.currentAdmin;
    if (token != null && token.isNotEmpty) {
      await _tokenStorage.writeToken(token);
    }
    if (admin != null) {
      await _tokenStorage.writeUserJson(
        jsonEncode({
          'id': admin.id,
          'name': admin.name,
          'phoneOrEmail': admin.phoneOrEmail,
          'role': admin.role,
          'isActive': admin.isActive,
          'permissions': admin.permissions,
          'storeId': admin.storeId,
        }),
      );
    }
    await _controller.loadFromDatabase();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _handleLogout() async {
    await _apiRepository.clearToken();
    _controller.setCurrentAdmin(null);
    await _tokenStorage.clearSession();
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sam Energy Admin',
      debugShowCheckedModeBanner: false,
      theme: SamEnergyTheme.lightTheme,
      home: _restoringSession
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final isAuthenticated = _controller.currentAdmin != null &&
                    (_apiRepository.authToken?.isNotEmpty ?? false);

                if (!isAuthenticated) {
                  return AdminLoginScreen(
                    controller: _controller,
                    apiRepository: _apiRepository,
                    onLoginSuccess: () => _handleLoginSuccess(),
                  );
                }

                return AdminDashboardScreen(
                  controller: _controller,
                  onLogout: () => _handleLogout(),
                );
              },
            ),
    );
  }
}
