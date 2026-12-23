class AdminUserModel {
  final String id;
  final String name;
  final String phoneOrEmail;
  final String role; // super_admin, admin, supervisor, store, user, customer
  final bool isActive;
  final List<String> permissions;
  final String? storeId;
  final String source; // admin_sam or sam_calc

  AdminUserModel({
    required this.id,
    required this.name,
    required this.phoneOrEmail,
    required this.role,
    required this.isActive,
    required this.permissions,
    this.storeId,
    this.source = 'admin_sam',
  });

  bool get isSuperAdmin => role == 'super_admin';
  bool get isAdmin => role == 'admin';
  bool get isAdminOrAbove => isSuperAdmin || isAdmin;
  bool get isFromSamCalc => source == 'sam_calc' || role == 'customer';

  bool hasPermission(String permission) {
    if (!isActive) return false;
    if (isAdminOrAbove) return true;
    return permissions.contains(permission);
  }

  bool canManageUsers() {
    if (!isActive) return false;
    return isAdminOrAbove;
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
      return storeId != null && storeId!.isNotEmpty && storeId == targetStoreId;
    }
    return false;
  }

  bool canManageOrders() {
    if (!isActive) return false;
    return isAdminOrAbove || role == 'store' || hasPermission('manage_orders');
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
    String? source,
  }) {
    return AdminUserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneOrEmail: phoneOrEmail ?? this.phoneOrEmail,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      permissions: permissions ?? List<String>.from(this.permissions),
      storeId: clearStoreId ? null : (storeId ?? this.storeId),
      source: source ?? this.source,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone_or_email': phoneOrEmail,
        'role': role,
        'is_active': isActive ? 1 : 0,
        'permissions_json': permissions.join(','),
        'store_id': storeId,
        'source': source,
      };

  factory AdminUserModel.fromMap(Map<String, dynamic> map) {
    final rawPerms = (map['permissions_json'] ?? map['permissions'] ?? '').toString();
    final perms = rawPerms.isEmpty
        ? <String>[]
        : rawPerms.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final activeVal = map['is_active'];
    final isActive = activeVal == true || activeVal == 1 || activeVal == '1';
    final role = (map['role'] ?? 'user').toString().toLowerCase();
    return AdminUserModel(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      phoneOrEmail: (map['phone_or_email'] ?? map['email'] ?? '').toString(),
      role: role,
      isActive: isActive,
      permissions: perms,
      storeId: map['store_id']?.toString(),
      source: (map['source'] ?? (role == 'customer' ? 'sam_calc' : 'admin_sam')).toString(),
    );
  }
}
