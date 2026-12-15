class AdminUserModel {
  final String id;
  final String name;
  final String phoneOrEmail;
  final String role; // admin, supervisor, store, user
  final bool isActive;
  final List<String> permissions;

  AdminUserModel({
    required this.id,
    required this.name,
    required this.phoneOrEmail,
    required this.role,
    required this.isActive,
    required this.permissions,
  });

  bool hasPermission(String permission) {
    if (!isActive) return false;
    if (role == 'admin') return true;
    return permissions.contains(permission);
  }

  AdminUserModel copyWith({
    String? id,
    String? name,
    String? phoneOrEmail,
    String? role,
    bool? isActive,
    List<String>? permissions,
  }) {
    return AdminUserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneOrEmail: phoneOrEmail ?? this.phoneOrEmail,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      permissions: permissions ?? List<String>.from(this.permissions),
    );
  }
}
