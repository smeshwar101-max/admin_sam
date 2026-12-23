import 'package:flutter_test/flutter_test.dart';
import 'package:sam_energy_admin/models/admin_user_model.dart';

void main() {
  test('AdminUserModel enforces role permissions and identifies Sam Calc users', () {
    final calcUser = AdminUserModel(
      id: 'u1',
      name: 'Calc User',
      phoneOrEmail: 'calc@example.com',
      role: 'customer',
      isActive: true,
      permissions: const ['create_study', 'submit_order'],
      source: 'sam_calc',
    );
    expect(calcUser.isFromSamCalc, isTrue);
    expect(calcUser.canManageUsers(), isFalse);
    expect(calcUser.canManageRole('admin'), isFalse);

    final superAdmin = AdminUserModel(
      id: 'u0',
      name: 'Super Admin',
      phoneOrEmail: 'admin@samenergy.local',
      role: 'super_admin',
      isActive: true,
      permissions: const ['manage_users'],
    );
    expect(superAdmin.canManageUsers(), isTrue);
    expect(superAdmin.canManageRole('admin'), isTrue);
  });
}
