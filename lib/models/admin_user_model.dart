class AdminUserModel {
  final String id;
  final String name;
  final String phoneOrEmail;
  final String role; // super_admin, admin, supervisor, store, user
  final bool isActive;
  final List<String> permissions;
  final String? storeId;

  AdminUserModel({
    required this.id,
    required this.name,
    required this.phoneOrEmail,
    required this.role,
    required this.isActive,
    required this.permissions,
    this.storeId,
  });

  bool get isSuperAdmin => role == 'super_admin';
  bool get isAdmin => role == 'admin';
  bool get isAdminOrAbove => isSuperAdmin || isAdmin;

  bool hasPermission(String permission) {
    if (!isActive) return false;
    if (isAdminOrAbove) return true;
    return permissions.contains(permission);
  }

  bool canManageUsers() {
    if (!isActive) return false;
    return isAdminOrAbove || hasPermission('manage_users');
  }

  bool canManageRole(String targetRole) {
    if (!isActive) return false;
    if (isSuperAdmin) return true;
    if (isAdmin) {
      return targetRole != 'super_admin' && targetRole != 'admin';
    }
    return false;
  }

  bool canViewStore(String targetStoreId) {
    if (!isActive) return false;
    if (isAdminOrAbove || role == 'supervisor' || role == 'user') return true;
    if (role == 'store') {
      return storeId != null && storeId!.isNotEmpty && storeId == targetStoreId;
    }
    return false;
  }

  bool canManageStoreProducts(String targetStoreId) {
    if (!isActive) return false;
    if (isAdminOrAbove) return true;
    if (role == 'store') {
      final ownsStore =
          storeId != null && storeId!.isNotEmpty && storeId == targetStoreId;
      return ownsStore &&
          (hasPermission('manage_own_products') ||
              hasPermission('manage_products') ||
              hasPermission('edit_prices') ||
              hasPermission('manage_stores'));
    }
    return false;
  }

  bool canCreateStudy() {
    if (!isActive) return false;
    if (isAdminOrAbove || role == 'supervisor' || role == 'user') return true;
    return hasPermission('create_study') ||
        hasPermission('calc_home') ||
        hasPermission('calc_factory') ||
        hasPermission('calc_pump');
  }

  bool canSubmitInvoiceOrder() {
    if (!isActive) return false;
    if (isAdminOrAbove || role == 'supervisor' || role == 'user') return true;
    return hasPermission('submit_order') ||
        hasPermission('create_invoice') ||
        hasPermission('manage_orders');
  }

  bool canEditCatalogOrPrices() {
    if (!isActive) return false;
    if (role == 'user' || role == 'supervisor') return false;
    if (isAdminOrAbove) return true;
    if (role == 'store') {
      return hasPermission('manage_own_products') ||
          hasPermission('manage_products') ||
          hasPermission('edit_prices') ||
          hasPermission('manage_stores');
    }
    return false;
  }

  AdminUserModel copyWith({
    String? id,
    String? name,
    String? phoneOrEmail,
    String? role,
    bool? isActive,
    List<String>? permissions,
    String? storeId,
    bool clearStoreId = false,
  }) {
    return AdminUserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneOrEmail: phoneOrEmail ?? this.phoneOrEmail,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      permissions: permissions ?? List<String>.from(this.permissions),
      storeId: clearStoreId ? null : (storeId ?? this.storeId),
    );
  }
}
