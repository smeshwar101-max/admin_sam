import 'package:flutter/material.dart';
import '../../../models/admin_user_model.dart';
import '../../../models/store_model.dart';

class UserPermissionDialog extends StatefulWidget {
  final AdminUserModel user;
  final AdminUserModel? actor;
  final List<StoreModel> availableStores;

  const UserPermissionDialog({
    super.key,
    required this.user,
    this.actor,
    this.availableStores = const [],
  });

  @override
  State<UserPermissionDialog> createState() => _UserPermissionDialogState();
}

class _UserPermissionDialogState extends State<UserPermissionDialog> {
  late String _selectedRole;
  late bool _isActive;
  late Set<String> _selectedPermissions;
  String? _selectedStoreId;

  static const Map<String, String> _roleLabels = {
    'super_admin': 'سوبر أدمن (Super Admin)',
    'admin': 'مدير النظام (Admin)',
    'supervisor': 'مشرف (Supervisor)',
    'store': 'مسؤول متجر (Store)',
    'user': 'مستخدم (User)',
  };

  static const Map<String, String> _permissionLabels = {
    'manage_users': 'إدارة المستخدمين والصلاحيات',
    'manage_stores': 'إدارة المتاجر وتفعيلها',
    'create_store': 'إضافة متاجر جديدة',
    'manage_products': 'إدارة منتجات كل المتاجر',
    'manage_own_products': 'إدارة منتجات المتجر الخاص',
    'edit_prices': 'تعديل الأسعار',
    'manage_orders': 'متابعة واعتماد طلبات المتاجر',
    'create_study': 'إنشاء وحفظ دراسات المشاريع',
    'submit_order': 'رفع طلبات إلى المتاجر',
  };

  bool get _actorIsSuperAdmin => widget.actor?.isSuperAdmin ?? false;

  List<String> get _allowedRoleKeys {
    if (_actorIsSuperAdmin || widget.actor == null) {
      return _roleLabels.keys.toList();
    }
    return const ['supervisor', 'store', 'user'];
  }

  @override
  void initState() {
    super.initState();
    _selectedRole = _roleLabels.containsKey(widget.user.role)
        ? widget.user.role
        : 'user';
    if (!_allowedRoleKeys.contains(_selectedRole)) {
      _selectedRole = 'user';
    }
    _isActive = widget.user.isActive;
    _selectedPermissions = Set<String>.from(widget.user.permissions);
    _selectedStoreId = widget.user.storeId;
  }

  void _applyDefaultPermissionsForRole(String role) {
    setState(() {
      _selectedRole = role;
      if (role != 'store') {
        _selectedStoreId = null;
      }
      switch (role) {
        case 'super_admin':
        case 'admin':
          _selectedPermissions = _permissionLabels.keys.toSet();
          break;
        case 'supervisor':
          _selectedPermissions = {
            'manage_orders',
            'create_study',
            'submit_order',
          };
          break;
        case 'store':
          _selectedPermissions = {
            'manage_own_products',
            'edit_prices',
            'manage_orders',
          };
          break;
        case 'user':
        default:
          _selectedPermissions = {
            'create_study',
            'submit_order',
          };
          break;
      }
    });
  }

  void _togglePermission(String permissionKey, bool? checked) {
    setState(() {
      if (checked == true) {
        _selectedPermissions.add(permissionKey);
      } else {
        _selectedPermissions.remove(permissionKey);
      }
    });
  }

  void _saveChanges() {
    final updatedUser = widget.user.copyWith(
      role: _selectedRole,
      isActive: _isActive,
      permissions: _selectedPermissions.toList(),
      storeId: _selectedRole == 'store' ? _selectedStoreId : null,
      clearStoreId: _selectedRole != 'store',
    );
    Navigator.of(context).pop(updatedUser);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text('تعديل صلاحيات: ${widget.user.name}'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'الحساب: ${widget.user.phoneOrEmail}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedRole,
                  decoration: const InputDecoration(
                    labelText: 'الدور الوظيفي',
                    border: OutlineInputBorder(),
                  ),
                  items: _allowedRoleKeys.map((roleKey) {
                    return DropdownMenuItem<String>(
                      value: roleKey,
                      child: Text(_roleLabels[roleKey] ?? roleKey),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      _applyDefaultPermissionsForRole(value);
                    }
                  },
                ),
                if (_selectedRole == 'store') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: widget.availableStores
                            .any((s) => s.id == _selectedStoreId)
                        ? _selectedStoreId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'المتجر المخصص للمسؤول',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.availableStores
                        .map(
                          (store) => DropdownMenuItem<String>(
                            value: store.id,
                            child: Text(store.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      setState(() => _selectedStoreId = value);
                    },
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل الحساب'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
                const Divider(),
                const Text(
                  'الصلاحيات الدقيقة',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ..._permissionLabels.entries.map((entry) {
                  final key = entry.key;
                  final label = entry.value;
                  final isLockedRole =
                      _selectedRole == 'super_admin' || _selectedRole == 'admin';
                  return CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(label),
                    value: isLockedRole
                        ? true
                        : _selectedPermissions.contains(key),
                    onChanged: isLockedRole
                        ? null
                        : (checked) => _togglePermission(key, checked),
                  );
                }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _saveChanges,
            child: const Text('حفظ الصلاحيات'),
          ),
        ],
      ),
    );
  }
}
