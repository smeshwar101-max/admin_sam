import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../models/admin_user_model.dart';
import '../../models/order_model.dart';
import '../../models/project_study_model.dart';
import '../../models/store_model.dart';
import '../../repositories/api_workspace_repository.dart';
import '../../services/audit_log_service.dart';
import '../../services/sam_calculator_bridge.dart';
import '../../widgets/order_details_dialog.dart';
import '../../widgets/sam_brand_logo.dart';
import '../project_study_detail_screen.dart';
import '../store_catalog_management_screen.dart';
import 'audit_log_screen.dart';
import 'widgets/bootstrap_diagnostics_banner.dart';
import 'widgets/store_form_dialog.dart';
import 'widgets/user_permission_dialog.dart';

class AdminDashboardScreen extends StatefulWidget {
  final AppWorkspaceController controller;
  final ApiWorkspaceRepository? apiRepository;
  final VoidCallback? onLogout;

  const AdminDashboardScreen({
    super.key,
    required this.controller,
    this.apiRepository,
    this.onLogout,
  });

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final SamCalculatorBridge _bridge;
  late final AuditLogService _auditLogService;

  String _orderStatusFilter = 'all';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (mounted) {
        setState(() {});
      }
    });
    _bridge = SamCalculatorBridge(controller: widget.controller);
    _auditLogService = AuditLogService(
      baseUrl: widget.apiRepository?.baseUrl ?? '',
      authToken: widget.apiRepository?.authToken,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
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

  Future<void> _submitOrderForStudy({
    required StoreModel store,
    required ProjectStudyModel study,
    required double amount,
    required String customerName,
    required String customerPhone,
    String notes = '',
  }) async {
    final created = _bridge.submitInvoiceOrder(
      store: store,
      study: study,
      amount: amount,
      customerName: customerName,
      customerPhone: customerPhone,
      notes: notes,
    );

    if (!mounted) return;
    if (created == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_bridge.lastBridgeError ?? 'تعذر إرسال الطلب.'),
        ),
      );
      return;
    }

    final actorId = widget.controller.currentAdmin?.id ?? 'unknown';
    await _auditLogService.recordAction(
      actionType: AuditActionType.createOrder,
      actorId: actorId,
      targetId: created.id,
      details: {
        'store_id': store.id,
        'study_id': study.id,
        'amount': amount,
      },
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم إنشاء الطلب #${created.id} بنجاح')),
    );
  }

  Future<void> _openCreateUserDialog() async {
    final draftUser = AdminUserModel(
      id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: '',
      phoneOrEmail: '',
      role: 'user',
      isActive: true,
      permissions: const [],
    );

    final result = await showDialog>(
      context: context,
      builder: (_) => UserPermissionDialog(user: draftUser),
    );
    if (result == null || !mounted) return;

    final user = result['user'] as AdminUserModel?;
    final password = (result['password'] as String?) ?? '123456';
    if (user == null) return;

    final ok = await widget.controller.createUser(user: user, password: password);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم إنشاء الحساب ${user.name}'
              : (widget.controller.lastError ?? 'تعذر إنشاء الحساب'),
        ),
      ),
    );
  }

  Future<void> _openStoreFormDialog({StoreModel? existing}) async {
    final store = await showDialog<StoreModel>(
      context: context,
      builder: (_) => StoreFormDialog(store: existing),
    );
    if (store == null || !mounted) return;

    final ok = widget.controller.addOrUpdateStore(store);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم حفظ بيانات المتجر ${store.name}'
              : (widget.controller.lastError ?? 'تعذر حفظ المتجر'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final admin = widget.controller.currentAdmin;
          final filteredOrders = widget.controller.orders.where((o) {
            if (_orderStatusFilter != 'all' && o.status.name != _orderStatusFilter) {
              return false;
            }
            if (_searchQuery.trim().isEmpty) return true;
            final q = _searchQuery.trim().toLowerCase();
            return o.id.toLowerCase().contains(q) ||
                o.storeName.toLowerCase().contains(q) ||
                o.requesterName.toLowerCase().contains(q);
          }).toList();

          return Scaffold(
            appBar: AppBar(
              title: const SamBrandLogo(
                size: 32,
                title: 'لوحة إدارة سام إنرجي',
                subtitle: 'Sam Energy Admin',
              ),
              actions: [
                IconButton(
                  tooltip: 'سجل التدقيق',
                  icon: const Icon(Icons.history),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AuditLogScreen(service: _auditLogService),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'مزامنة',
                  icon: const Icon(Icons.sync),
                  onPressed: () => widget.controller.syncWorkspaceToServer(),
                ),
                if (widget.onLogout != null)
                  IconButton(
                    tooltip: 'تسجيل الخروج',
                    icon: const Icon(Icons.logout),
                    onPressed: widget.onLogout,
                  ),
              ],
              bottom: TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: 'الطلبات'),
                  Tab(text: 'الدراسات'),
                  Tab(text: 'المتاجر'),
                  Tab(text: 'المستخدمون'),
                ],
              ),
            ),
            body: Column(
              children: [
                BootstrapDiagnosticsBanner(controller: widget.controller),
                if (_tabController.index == 0)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: const InputDecoration(
                              hintText: 'بحث برقم الطلب أو المتجر أو العميل...',
                              prefixIcon: Icon(Icons.search),
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<String>(
                          value: _orderStatusFilter,
                          items: const [
                            DropdownMenuItem(value: 'all', child: Text('الكل')),
                            DropdownMenuItem(value: 'pending', child: Text('قيد الانتظار')),
                            DropdownMenuItem(value: 'approved', child: Text('مقبول')),
                            DropdownMenuItem(value: 'rejected', child: Text('مرفوض')),
                            DropdownMenuItem(value: 'completed', child: Text('مكتمل')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _orderStatusFilter = v);
                          },
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      filteredOrders.isEmpty
                          ? const Center(child: Text('لا توجد طلبات أو فواتير مطابقة حالياً.'))
                          : ListView.builder(
                              itemCount: filteredOrders.length,
                              itemBuilder: (context, index) {
                                final order = filteredOrders[index];
                                return ListTile(
                                  title: Text('${order.storeName} • ${order.requesterName}'),
                                  subtitle: Text(
                                    'المبلغ: ${order.totalAmount.toStringAsFixed(0)} • الحالة: ${_statusLabel(order.status)}',
                                  ),
                                  onTap: () {
                                    showDialog<void>(
                                      context: context,
                                      builder: (_) => OrderDetailsDialog(
                                        order: order,
                                        statusLabelBuilder: _statusLabel,
                                        canChangeStatus: admin?.canManageOrders() ?? false,
                                        onStatusChanged: (newStatus) {
                                          widget.controller.updateOrderStatus(order.id, newStatus);
                                        },
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                      widget.controller.studies.isEmpty
                          ? const Center(child: Text('لا توجد دراسات مسجلة حالياً.'))
                          : ListView.builder(
                              itemCount: widget.controller.studies.length,
                              itemBuilder: (context, index) {
                                final study = widget.controller.studies[index];
                                return ListTile(
                                  title: Text(study.title),
                                  subtitle: Text(
                                    'النوع: ${study.studyType} • الإجمالي: ${study.estimatedTotal.toStringAsFixed(0)}',
                                  ),
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ProjectStudyDetailScreen(
                                          study: study,
                                          stores: widget.controller.stores,
                                          orders: widget.controller.orders,
                                          currentUserName: admin?.name ?? 'إداري',
                                          onOrderCreated: (newOrder) {
                                            widget.controller.createOrder(newOrder);
                                          },
                                          onOrderStatusChanged: (orderId, status) {
                                            widget.controller.updateOrderStatus(orderId, status);
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                      widget.controller.stores.isEmpty
                          ? const Center(child: Text('لا توجد متاجر ظاهرة حالياً.'))
                          : ListView.builder(
                              itemCount: widget.controller.stores.length,
                              itemBuilder: (context, index) {
                                final store = widget.controller.stores[index];
                                return ListTile(
                                  title: Text(store.name),
                                  subtitle: Text('الطلبات: ${store.ordersCount}'),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.inventory_2),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => StoreCatalogManagementScreen(
                                            store: store,
                                            controller: widget.controller,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  onTap: () => _openStoreFormDialog(existing: store),
                                );
                              },
                            ),
                      Builder(
                        builder: (context) {
                          if (!widget.controller.canManageUsers()) {
                            return const Center(
                              child: Text('لا تملك صلاحية إدارة المستخدمين.'),
                            );
                          }
                          if (widget.controller.users.isEmpty) {
                            return const Center(
                              child: Text('لا توجد حسابات مستخدمين مسجلة حالياً.'),
                            );
                          }
                          return ListView.builder(
                            itemCount: widget.controller.users.length,
                            itemBuilder: (context, index) {
                              final user = widget.controller.users[index];
                              return ListTile(
                                title: Text(user.name),
                                subtitle: Text('${user.role} • ${user.phoneOrEmail}'),
                                trailing: Switch(
                                  value: user.isActive,
                                  onChanged: (val) =>
                                      widget.controller.setUserActive(user.id, val),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton(
              onPressed: () {
                if (_tabController.index == 2) {
                  _openStoreFormDialog();
                } else if (_tabController.index == 3) {
                  _openCreateUserDialog();
                } else if (widget.controller.studies.isNotEmpty &&
                    widget.controller.stores.isNotEmpty) {
                  _submitOrderForStudy(
                    store: widget.controller.stores.first,
                    study: widget.controller.studies.first,
                    amount: widget.controller.studies.first.estimatedTotal,
                    customerName: admin?.name ?? 'عميل',
                    customerPhone: admin?.phoneOrEmail ?? '',
                  );
                }
              },
              child: const Icon(Icons.add),
            ),
          );
        },
      ),
    );
  }
}
