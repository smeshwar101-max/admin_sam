import 'dart:convert';
import 'package:flutter/material.dart';
import 'controllers/app_workspace_controller.dart';
import 'models/admin_user_model.dart';
import 'models/audit_log_entry.dart';
import 'repositories/api_workspace_repository.dart';
import 'repositories/sqlite_workspace_repository.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/admin_login_screen.dart';
import 'services/audit_log_service.dart';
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
  late final AuditLogService _auditService;
  late final ApiWorkspaceRepository _apiRepository;
  late final SqliteWorkspaceRepository _localRepository;
  late final AppWorkspaceController _controller;
  bool _restoringSession = true;

  @override
  void initState() {
    super.initState();
    _tokenStorage = SecureTokenStorage();
    _auditService = AuditLogService();
    _apiRepository = ApiWorkspaceRepository(
      baseUrl: kApiBaseUrl,
      tokenStorage: _tokenStorage,
    );
    _localRepository = SqliteWorkspaceRepository();
    _controller = AppWorkspaceController(
      repository: _apiRepository,
      localFallbackRepository: _localRepository,
    );
    _restoreSavedSession();
  }

  Future<void> _restoreSavedSession() async {
    try {
      await _auditService.loadLogs();

      final savedToken = await _tokenStorage.readToken();
      final savedUserJson = await _tokenStorage.readUserJson();

      if (savedToken != null && savedToken.isNotEmpty) {
        _apiRepository.authToken = savedToken;
        AdminUserModel? restoredUser;

        if (savedUserJson != null && savedUserJson.isNotEmpty) {
          final decoded = jsonDecode(savedUserJson);
          if (decoded is Map<String, dynamic>) {
            restoredUser = AdminUserModel(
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

        await _auditService.record(
          appName: 'admin_sam',
          actorId: restoredUser?.id ?? 'restored',
          actorName: restoredUser?.name ?? 'مستخدم مستعاد',
          actorRole: restoredUser?.role ?? 'unknown',
          actionType: _controller.lastError == null
              ? AuditActionType.sessionRestored
              : AuditActionType.bootstrapFailed,
          summary: _controller.lastError == null
              ? 'تمت استعادة الجلسة ومزامنة البيانات (المتاجر: ${_controller.stores.length}، الدراسات: ${_controller.studies.length}، الفواتير: ${_controller.orders.length}).'
              : 'تمت استعادة الجلسة مع تنبيه مزامنة: ${_controller.lastError}',
          success: _controller.lastError == null,
        );
      }
    } catch (e) {
      await _auditService.record(
        appName: 'admin_sam',
        actorId: 'system',
        actorName: 'النظام',
        actorRole: 'system',
        actionType: AuditActionType.bootstrapFailed,
        summary: 'تعذر استعادة الجلسة المحفوظة: $e',
        success: false,
      );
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

    await _auditService.record(
      appName: 'admin_sam',
      actorId: admin?.id ?? 'unknown',
      actorName: admin?.name ?? 'مستخدم غير معروف',
      actorRole: admin?.role ?? 'unknown',
      actionType: AuditActionType.loginSuccess,
      summary: 'تسجيل دخول ناجح (${admin?.phoneOrEmail ?? ''}).',
      targetId: admin?.id,
      success: true,
    );

    await _controller.loadFromDatabase();

    await _auditService.record(
      appName: 'admin_sam',
      actorId: admin?.id ?? 'unknown',
      actorName: admin?.name ?? 'مستخدم غير معروف',
      actorRole: admin?.role ?? 'unknown',
      actionType: _controller.lastError == null
          ? AuditActionType.bootstrapLoaded
          : AuditActionType.bootstrapFailed,
      summary: _controller.lastError == null
          ? 'تم تحميل بيانات مساحة العمل (المتاجر: ${_controller.stores.length}، الدراسات: ${_controller.studies.length}، الفواتير: ${_controller.orders.length}).'
          : 'فشل أو تنبيه أثناء تحميل البيانات: ${_controller.lastError}',
      success: _controller.lastError == null,
    );

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _handleLogout() async {
    final admin = _controller.currentAdmin;
    await _apiRepository.clearToken();
    _controller.setCurrentAdmin(null);
    await _tokenStorage.clearSession();

    await _auditService.record(
      appName: 'admin_sam',
      actorId: admin?.id ?? 'unknown',
      actorName: admin?.name ?? 'مستخدم غير معروف',
      actorRole: admin?.role ?? 'unknown',
      actionType: AuditActionType.logout,
      summary: 'تم تسجيل الخروج ومسح بيانات الجلسة.',
      targetId: admin?.id,
      success: true,
    );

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
                    auditService: _auditService,
                    onLoginSuccess: () => _handleLoginSuccess(),
                  );
                }

                return AdminDashboardScreen(
                  controller: _controller,
                  auditService: _auditService,
                  onLogout: () => _handleLogout(),
                );
              },
            ),
    );
  }
}
