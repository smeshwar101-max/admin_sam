import 'package:flutter/material.dart';
import '../controllers/app_workspace_controller.dart';
import '../models/store_model.dart';
import '../services/sam_calculator_bridge.dart';

class RoleAccessGuard {
  final AppWorkspaceController controller;
  final SamCalculatorBridge bridge;

  RoleAccessGuard({required this.controller})
      : bridge = SamCalculatorBridge(controller: controller);

  bool get canUseCalculator => bridge.canUseCalculator();

  bool get canSubmitOrder => bridge.canSubmitOrder();

  bool get canManageUsers => controller.canManageUsers();

  bool get canCreateStore => controller.canCreateStore();

  bool canManageStoreCatalog(String storeId) =>
      bridge.canManageStoreCatalog(storeId);

  void showAccessDenied(BuildContext context, {String? customMessage}) {
    final msg = customMessage ??
        bridge.lastBridgeError ??
        controller.lastError ??
        'عذراً، لا تملك الصلاحية اللازمة لتنفيذ هذا الإجراء.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  List<StoreModel> storesForCurrentRole({bool onlyActive = false}) {
    return onlyActive
        ? controller.visibleActiveStores
        : controller.visibleStores;
  }
}
