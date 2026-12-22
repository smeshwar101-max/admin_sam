import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../models/audit_log_entry.dart';
import '../../services/audit_log_service.dart';
import 'audit_log_screen.dart';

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
            'تحديث يدوي من الخادم (المتاجر: ${widget.controller.stores.length}، الدراسات: ${widget.controller.studies.length}، الفواتير: ${widget.controller.orders.length}).',
        success: widget.controller.lastError == null,
      );

      if (!mounted) return;
      final err = widget.controller.lastError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err == null
                ? 'تم تحديث البيانات من الخادم.'
                : 'تنبيه مزامنة: $err',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر التحديث: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Widget _buildOrdersTab() {
    final q = _searchQuery.trim().toLowerCase();
    final orders = widget.controller.orders.where((o) {
      final dynamic dyn = o;
      final status = (dyn.status ?? '').toString().toLowerCase();
      final matchesStatus = _orderStatusFilter == 'all' ||
          status == _orderStatusFilter ||
          (_orderStatusFilter == 'pending' &&
              (status.isEmpty || status == 'draft' || status == 'submitted')) ||
          (_orderStatusFilter == 'confirmed' && status == 'approved') ||
          (_orderStatusFilter == 'cancelled' && status == 'rejected');

      if (!matchesStatus) return false;
      if (q.isEmpty) return true;

      final id = (dyn.id ?? '').toString().toLowerCase();
      final storeName = (dyn.storeName ?? '').toString().toLowerCase();
      final customerName = (dyn.customerName ?? '').toString().toLowerCase();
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
                onPressed: _isRefreshing ? null : _refreshFromServer,
                icon: const Icon(Icons.sync),
                label: const Text('مزامنة'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('الكل'),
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
          if (orders.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: Text('لا توجد فواتير مطابقة.')),
            )
          else
            ...orders.map((o) {
              final dynamic dyn = o;
              final id = (dyn.id ?? '').toString();
              final storeName = (dyn.storeName ?? 'متجر').toString();
              final customerName = (dyn.customerName ?? '').toString();
              final total = (dyn.total ?? dyn.totalAmount ?? '').toString();
              final status = (dyn.status ?? 'pending').toString();

              return Card(
                child: ListTile(
                  title: Text('$storeName • $id'),
                  subtitle: Text(
                    'مقدم الطلب: $customerName • الإجمالي: $total • الحالة: $status',
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_selectedTabIndex) {
      case 1:
        return RefreshIndicator(
          onRefresh: _refreshFromServer,
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: widget.controller.stores.length,
            itemBuilder: (_, i) {
              final dynamic s = widget.controller.stores[i];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.storefront_outlined),
                  title: Text((s.name ?? 'متجر').toString()),
                  subtitle: Text('المعرف: ${(s.id ?? '').toString()}'),
                ),
              );
            },
          ),
        );
      case 2:
        return RefreshIndicator(
          onRefresh: _refreshFromServer,
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: widget.controller.studies.length,
            itemBuilder: (_, i) {
              final dynamic st = widget.controller.studies[i];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.solar_power_outlined),
                  title: Text((st.title ?? st.name ?? 'دراسة').toString()),
                  subtitle: Text('المعرف: ${(st.id ?? '').toString()}'),
                ),
              );
            },
          ),
        );
      case 3:
        return _buildOrdersTab();
      case 4:
        final admin = widget.controller.currentAdmin;
        return Center(
          child: Text(
            'المستخدم: ${admin?.name ?? '-'} • الدور: ${admin?.role ?? '-'}',
          ),
        );
      default:
        return RefreshIndicator(
          onRefresh: _refreshFromServer,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.controller.lastError != null)
                Card(
                  color: Colors.amber.shade50,
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_rounded),
                    title: const Text('تنبيه مزامنة'),
                    subtitle: Text(widget.controller.lastError.toString()),
                  ),
                ),
              Card(
                child: ListTile(
                  title: const Text('إحصاءات مساحة العمل'),
                  subtitle: Text(
                    'المتاجر: ${widget.controller.stores.length} • '
                    'الدراسات: ${widget.controller.studies.length} • '
                    'الفواتير: ${widget.controller.orders.length}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _isRefreshing ? null : _refreshFromServer,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة فحص Bootstrap وتحديث من الخادم'),
              ),
            ],
          ),
        );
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
