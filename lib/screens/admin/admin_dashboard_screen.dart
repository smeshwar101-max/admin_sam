import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../models/audit_log_entry.dart';
import '../../services/audit_log_service.dart';
import '../../widgets/sam_brand_logo.dart';
import 'audit_log_screen.dart';
import 'widgets/bootstrap_diagnostics_banner.dart';

class AdminDashboardScreen extends StatefulWidget {
  final AppWorkspaceController controller;
  final AuditLogService? auditService;
  final VoidCallback onLogout;

  const AdminDashboardScreen({
    super.key,
    required this.controller,
    this.auditService,
    required this.onLogout,
  });

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _selectedTabIndex = 0; // 0: الرئيسية, 1: المتاجر, 2: الدراسات, 3: الفواتير, 4: الصلاحيات
  String _orderStatusFilter = 'all'; // all | pending | confirmed | cancelled
  String _searchQuery = '';
  bool _isRefreshing = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  dynamic _readField(dynamic item, List<String> keys, {dynamic fallback}) {
    if (item == null) return fallback;
    if (item is Map) {
      for (final k in keys) {
        if (item.containsKey(k) && item[k] != null) return item[k];
      }
      return fallback;
    }
    for (final k in keys) {
      try {
        switch (k) {
          case 'id':
            final v = item.id;
            if (v != null) return v;
            break;
          case 'name':
            final v = item.name;
            if (v != null) return v;
            break;
          case 'title':
            final v = item.title;
            if (v != null) return v;
            break;
          case 'status':
            final v = item.status;
            if (v != null) return v;
            break;
          case 'storeName':
          case 'store_name':
            final v = k == 'storeName' ? item.storeName : item.store_name;
            if (v != null) return v;
            break;
          case 'customerName':
          case 'customer_name':
            final v =
                k == 'customerName' ? item.customerName : item.customer_name;
            if (v != null) return v;
            break;
          case 'total':
            final v = item.total;
            if (v != null) return v;
            break;
          case 'totalAmount':
          case 'total_amount':
            final v =
                k == 'totalAmount' ? item.totalAmount : item.total_amount;
            if (v != null) return v;
            break;
          case 'city':
            final v = item.city;
            if (v != null) return v;
            break;
          case 'phone':
            final v = item.phone;
            if (v != null) return v;
            break;
          case 'systemKw':
          case 'system_kw':
            final v = k == 'systemKw' ? item.systemKw : item.system_kw;
            if (v != null) return v;
            break;
          case 'estimatedCost':
          case 'estimated_cost':
            final v =
                k == 'estimatedCost' ? item.estimatedCost : item.estimated_cost;
            if (v != null) return v;
            break;
        }
      } catch (_) {}
    }
    return fallback;
  }

  String _normalizeStatus(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty || s == 'draft' || s == 'submitted' || s == 'pending') {
      return 'pending';
    }
    if (s == 'confirmed' || s == 'approved' || s == 'completed' || s == 'paid') {
      return 'confirmed';
    }
    if (s == 'cancelled' || s == 'canceled' || s == 'rejected') {
      return 'cancelled';
    }
    return s;
  }

  String _statusLabel(String raw) {
    switch (_normalizeStatus(raw)) {
      case 'confirmed':
        return 'مقبول';
      case 'cancelled':
        return 'مرفوض';
      default:
        return 'قيد الانتظار';
    }
  }

  Future<void> _refreshFromServer() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);

    try {
      final dynamic dynController = widget.controller;
      await dynController.loadFromDatabase();

      final admin = widget.controller.currentAdmin;
      await widget.auditService?.record(
        appName: 'admin_sam',
        actorId: admin?.id ?? 'unknown',
        actorName: admin?.name ?? 'مستخدم غير معروف',
        actorRole: admin?.role ?? 'unknown',
        actionType: AuditActionType.bootstrapLoaded,
        summary:
            'تحديث يدوي من الخادم (المتاجر: \${widget.controller.stores.length}، الدراسات: \${widget.controller.studies.length}، الفواتير: \${widget.controller.orders.length}).',
        success: widget.controller.lastError == null,
      );

      if (!mounted) return;
      final err = widget.controller.lastError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err == null
                ? 'تم تحديث البيانات من الخادم.'
                : 'تنبيه مزامنة: \$err',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر التحديث: \$e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _runQuickAction(String label, List<String> methodNames) async {
    final dynamic dynController = widget.controller;
    for (final name in methodNames) {
      try {
        switch (name) {
          case 'openNewStudyDialog':
            await dynController.openNewStudyDialog(context);
            return;
          case 'openNewOrderDialog':
            await dynController.openNewOrderDialog(context);
            return;
          case 'exportSqliteBackup':
            await dynController.exportSqliteBackup(context);
            return;
          case 'restoreSqliteBackup':
            await dynController.restoreSqliteBackup(context);
            return;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('الإجراء "\$label" متاح من شاشات القسم المختص.')),
    );
  }

  Widget _buildHomeTab() {
    final admin = widget.controller.currentAdmin;
    final storesCount = widget.controller.stores.length;
    final studiesCount = widget.controller.studies.length;
    final ordersCount = widget.controller.orders.length;

    return RefreshIndicator(
      onRefresh: _refreshFromServer,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BootstrapDiagnosticsBanner(
            controller: widget.controller,
            onRetry: _refreshFromServer,
          ),
          if (widget.controller.lastError != null) ...[
            const SizedBox(height: 10),
            Card(
              color: Colors.amber.shade50,
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded),
                title: const Text('تنبيه مزامنة'),
                subtitle: Text(widget.controller.lastError.toString()),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const SamBrandLogo(size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'منصة إدارة سام - Sam Energy',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          admin?.name ?? 'مستخدم إداري',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'الدور الحالي: \${admin?.role ?? 'unknown'}',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  count: storesCount,
                  label: 'المتاجر المتاحة',
                  onTap: () => setState(() => _selectedTabIndex = 1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  count: studiesCount,
                  label: 'الدراسات',
                  onTap: () => setState(() => _selectedTabIndex = 2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  count: ordersCount,
                  label: 'الفواتير / الطلبات',
                  onTap: () => setState(() => _selectedTabIndex = 3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () =>
                _runQuickAction('إجراء وحفظ دراسة جديدة', ['openNewStudyDialog']),
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('إجراء وحفظ دراسة جديدة'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () =>
                _runQuickAction('إرسال فاتورة شراء جديدة', ['openNewOrderDialog']),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('إرسال فاتورة شراء جديدة'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _runQuickAction(
              'تصدير نسخة احتياطية (SQLite)',
              ['exportSqliteBackup'],
            ),
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('تصدير نسخة احتياطية (SQLite)'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _runQuickAction(
              'استعادة نسخة احتياطية',
              ['restoreSqliteBackup'],
            ),
            icon: const Icon(Icons.download_outlined),
            label: const Text('استعادة نسخة احتياطية'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoresTab() {
    final stores = widget.controller.stores;
    return RefreshIndicator(
      onRefresh: _refreshFromServer,
      child: stores.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 140),
                Center(child: Text('لا توجد متاجر متاحة.')),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: stores.length,
              itemBuilder: (_, i) {
                final s = stores[i];
                final name = _readField(s, ['name', 'title'], fallback: 'متجر')
                    .toString();
                final id = _readField(s, ['id'], fallback: '').toString();
                final city = _readField(s, ['city'], fallback: '').toString();
                final phone = _readField(s, ['phone'], fallback: '').toString();

                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'المعرف: \$id'
                      '\${city.isNotEmpty ? ' • المدينة: \$city' : ''}'
                      '\${phone.isNotEmpty ? ' • الهاتف: \$phone' : ''}',
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildStudiesTab() {
    final studies = widget.controller.studies;
    return RefreshIndicator(
      onRefresh: _refreshFromServer,
      child: studies.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 140),
                Center(child: Text('لا توجد دراسات متاحة.')),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: studies.length,
              itemBuilder: (_, i) {
                final st = studies[i];
                final title = _readField(
                  st,
                  ['title', 'name'],
                  fallback: 'دراسة مشروع',
                ).toString();
                final id = _readField(st, ['id'], fallback: '').toString();
                final kw = _readField(
                  st,
                  ['systemKw', 'system_kw'],
                  fallback: '',
                ).toString();
                final cost = _readField(
                  st,
                  ['estimatedCost', 'estimated_cost'],
                  fallback: '',
                ).toString();

                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.solar_power_outlined),
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'المعرف: \$id'
                      '\${kw.isNotEmpty ? ' • القدرة: \$kw kW' : ''}'
                      '\${cost.isNotEmpty ? ' • التكلفة: \$cost' : ''}',
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildOrdersTab() {
    final q = _searchQuery.trim().toLowerCase();
    final allOrders = widget.controller.orders;

    final filtered = allOrders.where((o) {
      final rawStatus = _readField(o, ['status'], fallback: 'pending').toString();
      final normStatus = _normalizeStatus(rawStatus);

      final matchesStatus =
          _orderStatusFilter == 'all' || normStatus == _orderStatusFilter;
      if (!matchesStatus) return false;

      if (q.isEmpty) return true;
      final id = _readField(o, ['id'], fallback: '').toString().toLowerCase();
      final storeName = _readField(
        o,
        ['storeName', 'store_name'],
        fallback: '',
      ).toString().toLowerCase();
      final customerName = _readField(
        o,
        ['customerName', 'customer_name'],
        fallback: '',
      ).toString().toLowerCase();

      return id.contains(q) ||
          storeName.contains(q) ||
          customerName.contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: _refreshFromServer,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    hintText: 'بحث برقم الفاتورة أو المتجر...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _runQuickAction(
                  'إرسال فاتورة شراء جديدة',
                  ['openNewOrderDialog'],
                ),
                icon: const Icon(Icons.add),
                label: const Text('فاتورة'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('الكل (\${allOrders.length})'),
                  selected: _orderStatusFilter == 'all',
                  onSelected: (_) => setState(() => _orderStatusFilter = 'all'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('قيد الانتظار'),
                  selected: _orderStatusFilter == 'pending',
                  onSelected: (_) =>
                      setState(() => _orderStatusFilter = 'pending'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('مقبول'),
                  selected: _orderStatusFilter == 'confirmed',
                  onSelected: (_) =>
                      setState(() => _orderStatusFilter = 'confirmed'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('مرفوض'),
                  selected: _orderStatusFilter == 'cancelled',
                  onSelected: (_) =>
                      setState(() => _orderStatusFilter = 'cancelled'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  allOrders.isEmpty
                      ? 'لا توجد فواتير في مساحة العمل.'
                      : 'لا توجد فواتير مطابقة للفلتر أو البحث الحالي.',
                ),
              ),
            )
          else
            ...filtered.map((o) {
              final id = _readField(o, ['id'], fallback: '').toString();
              final storeName = _readField(
                o,
                ['storeName', 'store_name'],
                fallback: 'متجر',
              ).toString();
              final customerName = _readField(
                o,
                ['customerName', 'customer_name'],
                fallback: 'عميل',
              ).toString();
              final total = _readField(
                o,
                ['total', 'totalAmount', 'total_amount'],
                fallback: '0',
              ).toString();
              final status = _readField(
                o,
                ['status'],
                fallback: 'pending',
              ).toString();

              return Card(
                child: ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(
                    '\$storeName • \$id',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'مقدم الطلب: \$customerName • الإجمالي: \$total\n'
                    'الحالة: \${_statusLabel(status)}',
                  ),
                  isThreeLine: true,
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildPermissionsTab() {
    final admin = widget.controller.currentAdmin;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined),
            title: Text(admin?.name ?? 'مستخدم غير معروف'),
            subtitle: Text(
              'الدور: \${admin?.role ?? '-'}\n'
              'الحساب: \${admin?.phoneOrEmail ?? '-'}\n'
              'الحالة: \${(admin?.isActive ?? true) ? 'نشط' : 'موقوف'}',
            ),
            isThreeLine: true,
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    switch (_selectedTabIndex) {
      case 1:
        return _buildStoresTab();
      case 2:
        return _buildStudiesTab();
      case 3:
        return _buildOrdersTab();
      case 4:
        return _buildPermissionsTab();
      default:
        return _buildHomeTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('منصة إدارة سام - Sam Energy'),
          actions: [
            IconButton(
              tooltip: 'تحديث من الخادم',
              onPressed: _isRefreshing ? null : _refreshFromServer,
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'سجل العمليات',
              icon: const Icon(Icons.history),
              onPressed: () {
                final service = widget.auditService;
                if (service == null) return;
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AuditLogScreen(auditService: service),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'تسجيل الخروج',
              icon: const Icon(Icons.logout),
              onPressed: widget.onLogout,
            ),
          ],
        ),
        body: AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) => _buildBody(),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedTabIndex,
          onDestinationSelected: (i) => setState(() => _selectedTabIndex = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Icon(Icons.store_outlined),
              label: 'المتاجر',
            ),
            NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              label: 'الدراسات',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              label: 'الفواتير',
            ),
            NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              label: 'الصلاحيات',
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final int count;
  final String label;
  final VoidCallback onTap;

  const _StatCard({
    required this.count,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Card(
        elevation: 1.5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Text(
                '\$count',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
