class AdminUserModel {
  final String id;
  final String name;
  final String phoneOrEmail;
  final String role; // admin, supervisor, store, user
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

  bool hasPermission(String permission) {
    if (!isActive) return false;
    if (role == 'admin') return true;
    return permissions.contains(permission);
  }

  bool canViewStore(String targetStoreId) {
    if (!isActive) return false;
    if (role == 'admin' || role == 'user') return true;
    if (role == 'store') {
      return storeId != null && storeId!.isNotEmpty && storeId == targetStoreId;
    }
    return false;
  }

  bool canManageStoreProducts(String targetStoreId) {
    if (!isActive) return false;
    if (role == 'admin') return true;
    if (role == 'store') {
      final ownsStore =
          storeId != null && storeId!.isNotEmpty && storeId == targetStoreId;
      return ownsStore &&
          (hasPermission('manage_own_products') ||
              hasPermission('manage_products') ||
              hasPermission('manage_stores'));
    }
    return false;
  }

  bool canCreateStudy() {
    if (!isActive) return false;
    if (role == 'admin' || role == 'user') return true;
    return hasPermission('create_study') ||
        hasPermission('calc_home') ||
        hasPermission('calc_factory') ||
        hasPermission('calc_pump');
  }

  bool canSubmitInvoiceOrder() {
    if (!isActive) return false;
    if (role == 'admin' || role == 'user') return true;
    return hasPermission('submit_order') ||
        hasPermission('create_invoice') ||
        hasPermission('manage_orders');
  }

  bool canEditCatalogOrPrices() {
    if (!isActive) return false;
    if (role == 'user') return false;
    if (role == 'admin') return true;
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
  }) {
    return AdminUserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneOrEmail: phoneOrEmail ?? this.phoneOrEmail,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      permissions: permissions ?? List<String>.from(this.permissions),
      storeId: storeId ?? this.storeId,
    );
  }
}
