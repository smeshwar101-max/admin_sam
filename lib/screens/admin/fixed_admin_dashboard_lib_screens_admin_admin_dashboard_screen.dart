import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../models/admin_user_model.dart';
import '../../models/order_model.dart';
import '../../models/store_model.dart';
import '../../theme/sam_energy_theme.dart';
import '../../widgets/sam_brand_logo.dart';
import 'widgets/store_form_dialog.dart';
import 'widgets/user_permission_dialog.dart';

class AdminDashboardScreen extends StatefulWidget {
  final AppWorkspaceController controller;

  const AdminDashboardScreen({
    super.key,
    required this.controller,
  });

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _selectedIndex = 0;

  final TextEditingController _userSearchController = TextEditingController();
  final TextEditingController _storeSearchController = TextEditingController();
  final TextEditingController _orderSearchController = TextEditingController();

  String _userQuery = '';
  String _storeQuery = '';
  String _orderQuery = '';

  String _userStatusFilter = 'all'; // all | active | inactive
  String _storeStatusFilter = 'all'; // all | active | inactive
  String _orderStatusFilter = 'all'; // all | OrderStatus.name

  @override
  void dispose() {
    _userSearchController.dispose();
    _storeSearchController.dispose();
    _orderSearchController.dispose();
    super.dispose();
  }

  String _statusLabel(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return 'قيد الانتظار';
      case OrderStatus.approved:
        return 'مقبول';
      case OrderStatus.rejected:
        return 'مرفوض';
      case OrderStatus.completed:
        return 'مكتمل';
    }
  }

  Future<void> _openUserPermissionDialog(AdminUserModel user) async {
    if (!widget.controller.canManageUsers()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا تملك صلاحية تعديل المستخدمين')),
      );
      return;
    }

    final updatedUser = await showDialog<AdminUserModel>(
      context: context,
      barrierDismissible: false,
      builder: (context) => UserPermissionDialog(user: user),
    );

    if (updatedUser != null && mounted) {
      final saved = widget.controller.updateUserPermissionsAndRole(
        userId: updatedUser.id,
        role: updatedUser.role,
        isActive: updatedUser.isActive,
        permissions: updatedUser.permissions,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'تم تحديث دور وصلاحيات ${updatedUser.name}'
                : 'تعذر التحديث: لا تملك صلاحية إدارة المستخدمين',
          ),
        ),
      );
    }
  }

  Future<void> _openStoreFormDialog({StoreModel? existingStore}) async {
    final admin = widget.controller.currentAdmin;
    if (admin == null || !admin.hasPermission('manage_stores')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا تملك صلاحية إدارة المتاجر')),
      );
      return;
    }

    final savedStore = await showDialog<StoreModel>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StoreFormDialog(store: existingStore),
    );

    if (savedStore != null && mounted) {
      widget.controller.addOrUpdateStore(savedStore);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existingStore != null
                ? 'تم تحديث بيانات ${savedStore.name}'
                : 'تمت إضافة المتجر ${savedStore.name}',
          ),
        ),
      );
    }
  }

  Future<void> _runExport(Future<String> Function() action) async {
    try {
      final path = await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تجهيز ملف Excel بنجاح: $path')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصدير ملف Excel: $e')),
      );
    }
  }

  Future<void> _handleExportBackup() async {
    try {
      final path = await widget.controller.exportDatabaseBackup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تصدير النسخة الاحتياطية: $path')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل تصدير النسخة الاحتياطية: $e')),
      );
    }
  }

  Future<void> _handleRestoreBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      final selectedPath = result?.files.single.path;
      if (selectedPath == null) return;

      await widget.controller.restoreBackupAndReload(selectedPath);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت استعادة النسخة الاحتياطية وتحديث البيانات بنجاح.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشلت استعادة النسخة الاحتياطية: $e')),
      );
    }
  }

  Widget _buildSearchFilterAndExportBar({
    required TextEditingController searchController,
    required String searchHint,
    required String query,
    required ValueChanged<String> onQueryChanged,
    required VoidCallback onClearQuery,
    required List<({String value, String label})> statusOptions,
    required String selectedStatus,
    required ValueChanged<String> onStatusSelected,
    required Future<void> Function() onExportExcel,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: searchController,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText: searchHint,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      tooltip: 'مسح البحث',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        searchController.clear();
                        onClearQuery();
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: statusOptions.map((opt) {
                      final isSelected = selectedStatus == opt.value;
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: FilterChip(
                          label: Text(opt.label),
                          selected: isSelected,
                          onSelected: (_) => onStatusSelected(opt.value),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onExportExcel,
                icon: const Icon(Icons.table_view, size: 18),
                label: const Text('Excel'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpiBar(AppWorkspaceController c) {
    final activeUsersCount = c.users.where((u) => u.isActive).length;
    final activeStoresCount = c.stores.where((s) => s.isActive).length;
    final pendingOrdersCount =
        c.orders.where((o) => o.status == OrderStatus.pending).length;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _kpiCard(
            title: 'المستخدمون النشطون',
            value: '$activeUsersCount / ${c.users.length}',
            accentColor: SamEnergyTheme.primaryGreen,
            icon: Icons.people_alt_rounded,
          ),
          const SizedBox(width: 8),
          _kpiCard(
            title: 'المتاجر النشطة',
            value: '$activeStoresCount / ${c.stores.length}',
            accentColor: SamEnergyTheme.solarGold,
            icon: Icons.storefront_rounded,
          ),
          const SizedBox(width: 8),
          _kpiCard(
            title: 'طلبات معلقة',
            value: '$pendingOrdersCount',
            accentColor: SamEnergyTheme.emeraldAccent,
            icon: Icons.receipt_long_rounded,
          ),
        ],
      ),
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required Color accentColor,
    required IconData icon,
  }) {
    return Expanded(
      child: Card(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border(
              right: BorderSide(color: accentColor, width: 4),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, color: accentColor, size: 22),
              const SizedBox(height: 6),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: SamEnergyTheme.darkNavy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUsersTab(AppWorkspaceController c) {
    final q = _userQuery.trim().toLowerCase();
    final filteredUsers = c.users.where((user) {
      final matchesStatus = switch (_userStatusFilter) {
        'active' => user.isActive,
        'inactive' => !user.isActive,
        _ => true,
      };
      final matchesQuery = q.isEmpty ||
          user.name.toLowerCase().contains(q) ||
          user.phoneOrEmail.toLowerCase().contains(q) ||
          user.role.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return Column(
      children: [
        _buildSearchFilterAndExportBar(
          searchController: _userSearchController,
          searchHint: 'بحث باسم المستخدم أو الرقم أو الدور...',
          query: _userQuery,
          onQueryChanged: (val) => setState(() => _userQuery = val),
          onClearQuery: () => setState(() => _userQuery = ''),
          statusOptions: const [
            (value: 'all', label: 'الكل'),
            (value: 'active', label: 'نشط'),
            (value: 'inactive', label: 'موقوف'),
          ],
          selectedStatus: _userStatusFilter,
          onStatusSelected: (val) => setState(() => _userStatusFilter = val),
          onExportExcel: () => _runExport(
            () => c.exportFilteredUsersToExcel(filteredUsers),
          ),
        ),
        Expanded(
          child: filteredUsers.isEmpty
              ? const Center(child: Text('لا توجد نتائج مطابقة للبحث أو الحالة.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: filteredUsers.length,
                  itemBuilder: (context, index) {
                    final user = filteredUsers[index];
                    return Card(
                      child: ListTile(
                        onTap: () => _openUserPermissionDialog(user),
                        leading: CircleAvatar(
                          backgroundColor: SamEnergyTheme.primaryGreen
                              .withValues(alpha: 0.12),
                          child: const Icon(
                            Icons.person,
                            color: SamEnergyTheme.primaryGreen,
                          ),
                        ),
                        title: Text(
                          user.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'الدور: ${user.role} • ${user.isActive ? 'نشط' : 'موقوف'}\n'
                          'الصلاحيات: ${user.permissions.isEmpty ? 'بدون صلاحيات' : user.permissions.join(', ')}',
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'تعديل الدور والصلاحيات',
                              icon: const Icon(Icons.edit_attributes),
                              onPressed: () => _openUserPermissionDialog(user),
                            ),
                            Switch(
                              activeColor: SamEnergyTheme.primaryGreen,
                              value: user.isActive,
                              onChanged: (val) {
                                final ok = c.setUserActive(user.id, val);
                                if (!ok && mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'لا تملك صلاحية إدارة المستخدمين'),
                                    ),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildStoresTab(AppWorkspaceController c) {
    final q = _storeQuery.trim().toLowerCase();
    final filteredStores = c.stores.where((store) {
      final matchesStatus = switch (_storeStatusFilter) {
        'active' => store.isActive,
        'inactive' => !store.isActive,
        _ => true,
      };
      final matchesQuery = q.isEmpty ||
          store.name.toLowerCase().contains(q) ||
          store.cityOrBranch.toLowerCase().contains(q) ||
          store.managerName.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return Column(
      children: [
        _buildSearchFilterAndExportBar(
          searchController: _storeSearchController,
          searchHint: 'بحث باسم المتجر أو الفرع أو المسؤول...',
          query: _storeQuery,
          onQueryChanged: (val) => setState(() => _storeQuery = val),
          onClearQuery: () => setState(() => _storeQuery = ''),
          statusOptions: const [
            (value: 'all', label: 'الكل'),
            (value: 'active', label: 'نشط'),
            (value: 'inactive', label: 'موقوف'),
          ],
          selectedStatus: _storeStatusFilter,
          onStatusSelected: (val) => setState(() => _storeStatusFilter = val),
          onExportExcel: () => _runExport(
            () => c.exportFilteredStoresToExcel(filteredStores),
          ),
        ),
        Expanded(
          child: filteredStores.isEmpty
              ? const Center(child: Text('لا توجد متاجر مطابقة للبحث أو الحالة.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 84),
                  itemCount: filteredStores.length,
                  itemBuilder: (context, index) {
                    final store = filteredStores[index];
                    return Card(
                      child: ListTile(
                        onTap: () => _openStoreFormDialog(existingStore: store),
                        leading: CircleAvatar(
                          backgroundColor:
                              SamEnergyTheme.solarGold.withValues(alpha: 0.16),
                          child: const Icon(
                            Icons.storefront,
                            color: SamEnergyTheme.solarGold,
                          ),
                        ),
                        title: Text(
                          store.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${store.cityOrBranch} • المسؤول: ${store.managerName}\n'
                          'الطلبات: ${store.ordersCount} • ${store.isActive ? 'نشط' : 'موقوف'}',
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'تعديل بيانات المتجر',
                              icon: const Icon(Icons.edit),
                              onPressed: () =>
                                  _openStoreFormDialog(existingStore: store),
                            ),
                            Switch(
                              activeColor: SamEnergyTheme.primaryGreen,
                              value: store.isActive,
                              onChanged: (val) => c.setStoreActive(store.id, val),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildOrdersTab(AppWorkspaceController c) {
    final q = _orderQuery.trim().toLowerCase();
    final filteredOrders = c.orders.where((order) {
      final matchesStatus =
          _orderStatusFilter == 'all' || order.status.name == _orderStatusFilter;
      final matchesQuery = q.isEmpty ||
          order.id.toLowerCase().contains(q) ||
          order.storeName.toLowerCase().contains(q) ||
          order.requesterName.toLowerCase().contains(q) ||
          (order.linkedStudyId?.toLowerCase().contains(q) ?? false);
      return matchesStatus && matchesQuery;
    }).toList();

    return Column(
      children: [
        _buildSearchFilterAndExportBar(
          searchController: _orderSearchController,
          searchHint: 'بحث برقم الطلب أو المتجر أو الدراسة...',
          query: _orderQuery,
          onQueryChanged: (val) => setState(() => _orderQuery = val),
          onClearQuery: () => setState(() => _orderQuery = ''),
          statusOptions: [
            (value: 'all', label: 'الكل'),
            ...OrderStatus.values.map(
              (s) => (value: s.name, label: _statusLabel(s)),
            ),
          ],
          selectedStatus: _orderStatusFilter,
          onStatusSelected: (val) => setState(() => _orderStatusFilter = val),
          onExportExcel: () => _runExport(
            () => c.exportFilteredOrdersToExcel(filteredOrders, _statusLabel),
          ),
        ),
        Expanded(
          child: filteredOrders.isEmpty
              ? const Center(child: Text('لا توجد طلبات مطابقة للبحث أو الحالة.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: filteredOrders.length,
                  itemBuilder: (context, index) {
                    final order = filteredOrders[index];
                    return Card(
                      child: ListTile(
                        title: Text(
                          'طلب #${order.id} - ${order.storeName}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'المقدّم: ${order.requesterName} • الإجمالي: ${order.totalAmount}'
                          '${order.linkedStudyId != null ? ' • دراسة: ${order.linkedStudyId}' : ''}',
                        ),
                        trailing: DropdownButton<OrderStatus>(
                          value: order.status,
                          onChanged: (newStatus) {
                            if (newStatus != null) {
                              c.updateOrderStatus(order.id, newStatus);
                            }
                          },
                          items: OrderStatus.values.map((status) {
                            return DropdownMenuItem(
                              value: status,
                              child: Text(_statusLabel(status)),
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final tabs = [
          _buildUsersTab(c),
          _buildStoresTab(c),
          _buildOrdersTab(c),
        ];

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(
              title: const SamBrandLogo(
                size: 36,
                title: 'منصة إدارة سام',
                subtitle: 'Sam Energy • لوحة التحكم',
              ),
              actions: [
                IconButton(
                  tooltip: 'تحديث البيانات',
                  icon: const Icon(Icons.refresh),
                  onPressed: c.isLoading ? null : c.loadFromDatabase,
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات قاعدة البيانات',
                  onSelected: (value) {
                    if (value == 'backup') {
                      _handleExportBackup();
                    } else if (value == 'restore') {
                      _handleRestoreBackup();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'backup',
                      child: Text('تصدير نسخة احتياطية (.db)'),
                    ),
                    PopupMenuItem(
                      value: 'restore',
                      child: Text('استعادة نسخة احتياطية'),
                    ),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                if (c.isLoading) const LinearProgressIndicator(),
                _buildKpiBar(c),
                Expanded(child: tabs[_selectedIndex]),
              ],
            ),
            floatingActionButton: _selectedIndex == 1
                ? FloatingActionButton.extended(
                    onPressed: () => _openStoreFormDialog(),
                    icon: const Icon(Icons.add_business),
                    label: const Text('إضافة متجر'),
                  )
                : null,
            bottomNavigationBar: BottomNavigationBar(
              currentIndex: _selectedIndex,
              onTap: (index) => setState(() => _selectedIndex = index),
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.people),
                  label: 'المستخدمون',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.storefront),
                  label: 'المتاجر',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.receipt_long),
                  label: 'الطلبات',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
