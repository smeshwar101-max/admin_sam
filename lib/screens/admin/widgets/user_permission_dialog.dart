import 'package:flutter/material.dart';
import '../../../models/admin_user_model.dart';

class UserPermissionDialog extends StatefulWidget {
  final AdminUserModel user;

  const UserPermissionDialog({
    super.key,
    required this.user,
  });

  @override
  State<UserPermissionDialog> createState() => _UserPermissionDialogState();
}

class _UserPermissionDialogState extends State<UserPermissionDialog> {
  late String _selectedRole;
  late bool _isActive;
  late Set<String> _selectedPermissions;

  static const Map<String, String> _roleLabels = {
    'admin': 'مدير النظام (Admin)',
    'supervisor': 'مشرف (Supervisor)',
    'store': 'مسؤول متجر (Store)',
    'user': 'مستخدم (User)',
  };

  static const Map<String, String> _permissionLabels = {
    'manage_users': 'إدارة المستخدمين والصلاحيات',
    'manage_stores': 'إدارة المتاجر وتفعيلها',
    'manage_orders': 'متابعة واعتماد طلبات المتاجر',
    'create_study': 'إنشاء وحفظ دراسات المشاريع',
    'submit_order': 'رفع طلبات إلى المتاجر',
  };

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.user.role;
    _isActive = widget.user.isActive;
    _selectedPermissions = Set<String>.from(widget.user.permissions);
  }

  void _applyDefaultPermissionsForRole(String role) {
    setState(() {
      _selectedRole = role;
      switch (role) {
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
          _selectedPermissions = {'manage_orders'};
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
                  value: _roleLabels.containsKey(_selectedRole)
                      ? _selectedRole
                      : 'user',
                  decoration: const InputDecoration(
                    labelText: 'الدور الوظيفي',
                    border: OutlineInputBorder(),
                  ),
                  items: _roleLabels.entries.map((entry) {
                    return DropdownMenuItem<String>(
                      value: entry.key,
                      child: Text(entry.value),
                    );
                  }).toList(),
                  onChanged: (newRole) {
                    if (newRole != null) {
                      _applyDefaultPermissionsForRole(newRole);
                    }
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('حالة الحساب'),
                  subtitle:
                      Text(_isActive ? 'نشط ومسموح بالدخول' : 'موقوف مؤقتاً'),
                  value: _isActive,
                  onChanged: (val) => setState(() => _isActive = val),
                ),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'الصلاحيات الممنوحة:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ..._permissionLabels.entries.map((entry) {
                  final key = entry.key;
                  final label = entry.value;
                  return CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(label, style: const TextStyle(fontSize: 14)),
                    value: _selectedPermissions.contains(key),
                    onChanged: (checked) => _togglePermission(key, checked),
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
          ElevatedButton(
            onPressed: _saveChanges,
            child: const Text('حفظ التعديلات'),
          ),
        ],
      ),
    );
  }
}
