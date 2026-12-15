import 'package:flutter/material.dart';
import 'controllers/app_workspace_controller.dart';
import 'models/admin_user_model.dart';
import 'models/store_model.dart';
import 'repositories/sqlite_workspace_repository.dart';
import 'repositories/workspace_repository.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'theme/sam_energy_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final sqliteRepo = SqliteWorkspaceRepository();
  final initialAdmin = AdminUserModel(
    id: 'u_admin',
    name: 'مدير النظام - سام انرجي',
    phoneOrEmail: '770000000',
    role: 'admin',
    isActive: true,
    permissions: const [
      'manage_users',
      'manage_stores',
      'manage_orders',
      'create_study',
      'submit_order',
    ],
  );

  await sqliteRepo.seedIfEmpty(
    WorkspaceSnapshot(
      users: [initialAdmin],
      stores: [
        StoreModel(
          id: 's_1',
          name: 'متجر سام انرجي الرئيسي',
          cityOrBranch: 'صنعاء - شارع تعز',
          managerName: 'سالم قاسم',
          isActive: true,
          ordersCount: 0,
        ),
      ],
      studies: const [],
      orders: const [],
    ),
  );

  final workspaceController = AppWorkspaceController(
    repository: sqliteRepo,
    currentAdmin: initialAdmin,
  );
  await workspaceController.loadFromDatabase();

  runApp(
    MaterialApp(
      title: 'منصة إدارة سام - Sam Energy',
      debugShowCheckedModeBanner: false,
      theme: SamEnergyTheme.lightTheme,
      home: AdminDashboardScreen(controller: workspaceController),
    ),
  );
}
