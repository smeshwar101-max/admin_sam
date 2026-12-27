import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../models/admin_user_model.dart';
import '../../models/audit_log_entry.dart';
import '../../models/order_model.dart';
import '../../models/project_study_model.dart';
import '../../models/store_model.dart';
import '../../services/audit_log_service.dart';
import '../../services/sam_calculator_bridge.dart';
import '../../widgets/sam_brand_logo.dart';
import '../store_catalog_management_screen.dart';
import 'audit_log_screen.dart';
import 'widgets/bootstrap_diagnostics_banner.dart';
import 'widgets/store_form_dialog.dart';
import 'widgets/user_permission_dialog.dart';

class AdminDashboardScreen extends StatefulWidget {
  final AppWorkspaceController controller;
  final AuditLogService? auditService;
  final VoidCallback? onLogout;

  const AdminDashboardScreen({
    super.key,
    required this.controller,
    this.auditService,
    this.onLogout,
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

  late final SamCalculatorBridge _bridge;

  @override
  void initState() {
    super.initState();
    _bridge = SamCalculatorBridge(controller: widget.controller);
  }

  @override
  void dispose() {
    _userSearchController.dispose();
    _storeSearchController.dispose();
    _orderSearchController.dispose();
    super.dispose();
  }

  Future<void> _logAudit({
    required AuditActionType actionType,
    required String summary,
    String? targetId,
    bool success = true,
  }) async {
    final service = widget.auditService;
    if (service == null) return;
    final admin = widget.controller.currentAdmin;
    await service.record(
      appName: 'admin_sam',
      actorId: admin?.id ?? 'unknown',
      actorName: admin?.name ?? 'مستخدم غير معروف',
      actorRole: admin?.role ?? 'unknown',
      actionType: actionType,
      summary: summary,
      targetId: targetId,
      success: success,
    );
  }

  void _openAuditLogScreen() {
    final service = widget.auditService;
    if (service == null) {
      _showMessage('خدمة سجل العمليات غير مفعلة حالياً.');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AuditLogScreen(auditService: service),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _showControllerErrorIfAny([String fallback = 'تعذر إتمام العملية.']) {
    final err = widget.controller.lastError ??
        _bridge.lastBridgeError ??
        fallback;
    _showMessage(err);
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
      _showMessage('عذراً، لا تملك صلاحية تعديل المستخدمين أو الصلاحيات.');
      return;
    }

    final updatedUser = await showDialog<AdminUserModel>(
      context: context,
      barrierDismissible: false,
      builder: (context) => UserPermissionDialog(
        user: user,
        actor: widget.controller.currentAdmin,
        availableStores: widget.controller.stores.toList(),
      ),
    );

    if (updatedUser != null && mounted) {
      final actor = widget.controller.currentAdmin;
      if (actor != null && !actor.canManageRole(updatedUser.role)) {
        _showMessage(
          'عذراً، إدارة أدوار super_admin وadmin مقتصرة على السوبر أدمن.',
        );
        return;
      }

      final saved = widget.controller.updateUserPermissionsAndRole(
        userId: updatedUser.id,
        role: updatedUser.role,
        isActive: updatedUser.isActive,
        permissions: updatedUser.permissions,
        storeId: updatedUser.storeId,
      );

      if (!saved) {
        _showControllerErrorIfAny('تعذّر تحديث صلاحيات المستخدم.');
        await _logAudit(
          actionType: AuditActionType.userPermissionsUpdated,
          summary: 'فشل تحديث صلاحيات ${updatedUser.name}.',
          targetId: updatedUser.id,
          success: false,
        );
      } else {
        _showMessage('تم تحديث بيانات وصلاحيات ${updatedUser.name}.');
        await _logAudit(
          actionType: AuditActionType.userPermissionsUpdated,
          summary:
              'تحديث دور ${updatedUser.name} إلى ${updatedUser.role} (نشط: ${updatedUser.isActive}).',
          targetId: updatedUser.id,
          success: true,
        );
      }
    }
  }

  Future<void> _openCreateUserDialog() async {
    if (!widget.controller.canManageUsers()) {
      _showMessage('عذراً، إنشاء المستخدمين مقتصر على مدير النظام.');
      return;
    }

    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final phoneOrEmailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();

    String selectedRole = 'store_staff';
    String? selectedStoreId = widget.controller.stores.isNotEmpty
        ? widget.controller.stores.first.id
        : null;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: const Text('إضافة مستخدم جديد'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الكامل',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: phoneOrEmailCtrl,
                      decoration: const InputDecoration(
                        labelText: 'البريد الإلكتروني أو رقم الهاتف',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'كلمة المرور',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.length < 6)
                          ? '6 أحرف على الأقل'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'الدور',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'supervisor',
                          child: Text('مشرف (Supervisor)'),
                        ),
                        DropdownMenuItem(
                          value: 'store_staff',
                          child: Text('موظف متجر (Store Staff)'),
                        ),
                      ],
                      onChanged: isSaving
                          ? null
                          : (val) => setModalState(
                                () => selectedRole = val ?? 'store_staff',
                              ),
                    ),
                    if (widget.controller.stores.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: selectedStoreId,
                        decoration: const InputDecoration(
                          labelText: 'المتجر المرتبط',
                          border: OutlineInputBorder(),
                        ),
                        items: widget.controller.stores
                            .map(
                              (s) => DropdownMenuItem<String>(
                                value: s.id,
                                child: Text(s.name),
                              ),
                            )
                            .toList(),
                        onChanged: isSaving
                            ? null
                            : (val) => setModalState(() => selectedStoreId = val),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setModalState(() => isSaving = true);

                        final newUser = AdminUserModel(
                          id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
                          name: nameCtrl.text.trim(),
                          phoneOrEmail: phoneOrEmailCtrl.text.trim(),
                          role: selectedRole,
                          isActive: true,
                          permissions: const [],
                          storeId: selectedStoreId,
                        );

                        try {
                          final saved = await widget.controller.createUser(
                            user: newUser,
                            password: passwordCtrl.text,
                          );
                          if (!saved) {
                            throw StateError(
                              widget.controller.lastError ??
                                  'تعذّر حفظ المستخدم الجديد في الخادم.',
                            );
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            _showMessage('تم إنشاء حساب ${newUser.name}.');
                          }
                          await _logAudit(
                            actionType: AuditActionType.userCreated,
                            summary:
                                'إنشاء حساب ${newUser.name} بدور ${newUser.role}.',
                            targetId: newUser.id,
                            success: true,
                          );
                        } catch (e) {
                          setModalState(() => isSaving = false);
                          if (mounted) {
                            _showMessage('تعذّر إنشاء الحساب: $e');
                          }
                          await _logAudit(
                            actionType: AuditActionType.userCreated,
                            summary: 'فشل إنشاء حساب ${newUser.name}: $e',
                            targetId: newUser.id,
                            success: false,
                          );
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );

    nameCtrl.dispose();
    phoneOrEmailCtrl.dispose();
    passwordCtrl.dispose();
  }

  Future<void> _openStoreFormDialog({StoreModel? store}) async {
    final isEditing = store != null;
    if (!isEditing && !widget.controller.canCreateStore()) {
      _showMessage(
        'عذراً، إضافة متجر جديد متاحة للأدمن فقط ولا يمكن للمستخدم أو التاجر إضافة متجر آخر.',
      );
      return;
    }

    if (isEditing && !widget.controller.canManageStore(store.id)) {
      _showMessage(
        'عذراً، يمكنك إدارة متجرك المخصص فقط ولا يحق لك تعديل متاجر أخرى.',
      );
      return;
    }

    final result = await showDialog<StoreModel>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StoreFormDialog(store: store),
    );

    if (result != null && mounted) {
      final ok = widget.controller.addOrUpdateStore(result);
      if (!ok) {
        _showControllerErrorIfAny('تعذّر حفظ بيانات المتجر.');
        await _logAudit(
          actionType: AuditActionType.storeSaved,
          summary: 'فشل حفظ المتجر ${result.name}.',
          targetId: result.id,
          success: false,
        );
      } else {
        _showMessage(
          isEditing ? 'تم تحديث بيانات المتجر.' : 'تمت إضافة المتجر بنجاح.',
        );
        await _logAudit(
          actionType: AuditActionType.storeSaved,
          summary: isEditing
              ? 'تحديث بيانات المتجر: ${result.name}.'
              : 'إضافة متجر جديد: ${result.name}.',
          targetId: result.id,
          success: true,
        );
      }
    }
  }

  void _openStoreProducts(StoreModel store) {
    final admin = widget.controller.currentAdmin;
    if (admin == null || !admin.isActive || !admin.canViewStore(store.id)) {
      _showMessage(
        'عذراً، يمكنك الاطلاع على متجرك المخصص فقط ولا يظهر لك باقي المتاجر.',
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoreCatalogManagementScreen(
          controller: widget.controller,
          store: store,
        ),
      ),
    );
  }

  Future<void> _openCreateStudyDialog() async {
    if (!_bridge.canUseCalculator()) {
      _showMessage(
        _bridge.lastBridgeError ??
            'عذراً، لا تملك صلاحية عمل أو حفظ دراسة جديدة.',
      );
      return;
    }

    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String studyType = 'home';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('دراسة منظومة جديدة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'عنوان الدراسة / المشروع',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: studyType,
                  decoration: const InputDecoration(
                    labelText: 'نوع المنظومة',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'home', child: Text('منزلية')),
                    DropdownMenuItem(value: 'factory', child: Text('مصانع')),
                    DropdownMenuItem(value: 'pump', child: Text('غطاس / زراعي')),
                  ],
                  onChanged: (val) {
                    if (val != null) studyType = val;
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'التكلفة التقديرية',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات الدراسة',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ الدراسة'),
            ),
          ],
        ),
      ),
    );

    if (created == true && mounted) {
      final amount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
      final study = _bridge.recordStudyFromCalculator(
        title: titleCtrl.text,
        studyType: studyType,
        estimatedTotal: amount,
        summaryNotes: notesCtrl.text,
      );

      if (study == null) {
        _showControllerErrorIfAny('تعذّر حفظ الدراسة.');
        await _logAudit(
          actionType: AuditActionType.studySaved,
          summary: 'فشل حفظ دراسة جديدة.',
          success: false,
        );
      } else {
        _showMessage('تم حفظ الدراسة: ${study.title}');
        await _logAudit(
          actionType: AuditActionType.studySaved,
          summary:
              'حفظ دراسة ${study.title} (${study.studyType}) بتقدير ${study.estimatedTotal.toStringAsFixed(0)}.',
          targetId: study.id,
          success: true,
        );
      }
    }

    titleCtrl.dispose();
    amountCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _openSubmitOrderSheet({ProjectStudyModel? study}) async {
    if (!_bridge.canSubmitOrder()) {
      _showMessage(
        _bridge.lastBridgeError ??
            'عذراً، لا تملك صلاحية إرسال فاتورة الشراء.',
      );
      return;
    }

    final availableStores = widget.controller.visibleActiveStores;
    if (availableStores.isEmpty) {
      _showMessage('لا توجد متاجر نشطة متاحة لإرسال الفاتورة.');
      return;
    }

    final amountCtrl = TextEditingController(
      text: (study != null && study.estimatedTotal > 0)
          ? study.estimatedTotal.toStringAsFixed(0)
          : '',
    );
    String selectedStoreId = availableStores.first.id;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(study != null
              ? 'إرسال فاتورة من دراسة: ${study.title}'
              : 'إرسال فاتورة شراء جديدة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedStoreId,
                decoration: const InputDecoration(
                  labelText: 'اختر المتجر',
                  border: OutlineInputBorder(),
                ),
                items: availableStores
                    .map(
                      (s) => DropdownMenuItem<String>(
                        value: s.id,
                        child: Text('${s.name} (${s.cityOrBranch})'),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) selectedStoreId = val;
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'قيمة الفاتورة',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إرسال الفاتورة'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final store = availableStores.firstWhere(
        (s) => s.id == selectedStoreId,
        orElse: () => availableStores.first,
      );
      final amount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
      final order = _bridge.submitInvoiceOrder(
        store: store,
        requesterName: widget.controller.currentAdmin?.name ?? 'مستخدم',
        totalAmount: amount,
        linkedStudyId: study?.id,
      );

      if (order == null) {
        _showControllerErrorIfAny('تعذّر إرسال فاتورة الشراء.');
        await _logAudit(
          actionType: AuditActionType.orderCreated,
          summary: 'فشل إرسال فاتورة للمتجر ${store.name}.',
          targetId: store.id,
          success: false,
        );
      } else {
        _showMessage('تم إرسال الفاتورة بنجاح (#${order.id}).');
        await _logAudit(
          actionType: AuditActionType.orderCreated,
          summary:
              'إرسال فاتورة للمتجر ${store.name} بقيمة ${order.totalAmount.toStringAsFixed(0)}.',
          targetId: order.id,
          success: true,
        );
      }
    }

    amountCtrl.dispose();
  }

  Future<void> _exportBackup() async {
    try {
      await widget.controller.exportDatabaseBackup();
      _showMessage('تم تصدير النسخة الاحتياطية بنجاح.');
      await _logAudit(
        actionType: AuditActionType.backupExported,
        summary: 'تصدير نسخة احتياطية SQLite.',
        success: true,
      );
    } catch (e) {
      _showMessage('تعذر تصدير النسخة الاحتياطية: $e');
      await _logAudit(
        actionType: AuditActionType.backupExported,
        summary: 'فشل تصدير النسخة الاحتياطية: $e',
        success: false,
      );
    }
  }

  Future<void> _restoreBackup() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );
      final path = picked?.files.single.path;
      if (path == null || path.isEmpty) return;

      await widget.controller.restoreBackupAndReload(path);
      _showMessage('تمت استعادة النسخة الاحتياطية وتحديث البيانات.');
      await _logAudit(
        actionType: AuditActionType.backupRestored,
        summary: 'استعادة نسخة احتياطية وتحديث البيانات.',
        success: true,
      );
    } catch (e) {
      _showMessage('تعذر استعادة النسخة الاحتياطية: $e');
      await _logAudit(
        actionType: AuditActionType.backupRestored,
        summary: 'فشل استعادة النسخة الاحتياطية: $e',
        success: false,
      );
    }
  }

  Widget _buildOverviewTab() {
    final storesCount = widget.controller.visibleStores.length;
    final studiesCount = widget.controller.studies.length;
    final ordersCount = widget.controller.orders.length;
    final role = widget.controller.currentAdmin?.role ?? 'user';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        BootstrapDiagnosticsBanner(controller: widget.controller),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const SamBrandLogo(size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.controller.currentAdmin?.name ?? 'حساب النظام',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text('الدور الحالي: $role'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _StatCard(label: 'المتاجر المتاحة', value: '$storesCount'),
            _StatCard(label: 'الدراسات', value: '$studiesCount'),
            _StatCard(label: 'الفواتير / الطلبات', value: '$ordersCount'),
          ],
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _openCreateStudyDialog,
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('إجراء وحفظ دراسة جديدة'),
        ),
        const SizedBox(height: 8),
        ElevatedButton.icon(
          onPressed: () => _openSubmitOrderSheet(),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('إرسال فاتورة شراء جديدة'),
        ),
        if (widget.auditService != null &&
            widget.controller.canManageUsers()) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _openAuditLogScreen,
            icon: const Icon(Icons.history),
            label: const Text('سجل العمليات (Audit Log)'),
          ),
        ],
        if (widget.controller.canManageUsers()) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _exportBackup,
            icon: const Icon(Icons.upload_file),
            label: const Text('تصدير نسخة احتياطية (SQLite)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _restoreBackup,
            icon: const Icon(Icons.download),
            label: const Text('استعادة نسخة احتياطية'),
          ),
        ],
      ],
    );
  }

  Widget _buildStoresTab() {
    final roleStores = widget.controller.visibleStores.where((store) {
      final matchesQuery = _storeQuery.isEmpty ||
          store.name.toLowerCase().contains(_storeQuery.toLowerCase()) ||
          store.cityOrBranch.toLowerCase().contains(_storeQuery.toLowerCase());
      final matchesStatus = _storeStatusFilter == 'all' ||
          (_storeStatusFilter == 'active' && store.isActive) ||
          (_storeStatusFilter == 'inactive' && !store.isActive);
      return matchesQuery && matchesStatus;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _storeSearchController,
                  decoration: const InputDecoration(
                    hintText: 'بحث باسم المتجر أو الفرع...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _storeQuery = v.trim()),
                ),
              ),
              const SizedBox(width: 8),
              if (widget.controller.canCreateStore())
                ElevatedButton.icon(
                  onPressed: () => _openStoreFormDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة متجر'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('الكل'),
                selected: _storeStatusFilter == 'all',
                onSelected: (_) => setState(() => _storeStatusFilter = 'all'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('نشط'),
                selected: _storeStatusFilter == 'active',
                onSelected: (_) => setState(() => _storeStatusFilter = 'active'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('موقوف'),
                selected: _storeStatusFilter == 'inactive',
                onSelected: (_) =>
                    setState(() => _storeStatusFilter = 'inactive'),
              ),
            ],
          ),
        ),
        Expanded(
          child: roleStores.isEmpty
              ? const Center(child: Text('لا توجد متاجر مطابقة لصلاحياتك.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: roleStores.length,
                  itemBuilder: (context, index) {
                    final store = roleStores[index];
                    final canEditStore =
                        widget.controller.canManageStore(store.id);
                    return Card(
                      child: ListTile(
                        title: Text(store.name),
                        subtitle: Text(
                          '${store.cityOrBranch} • المسؤول: ${store.managerName} • الطلبات: ${store.ordersCount}',
                        ),
                        onTap: () => _openStoreProducts(store),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => _openStoreProducts(store),
                              child: const Text('المنتجات والأسعار'),
                            ),
                            if (canEditStore)
                              IconButton(
                                icon: const Icon(Icons.edit),
                                tooltip: 'تعديل المتجر',
                                onPressed: () =>
                                    _openStoreFormDialog(store: store),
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

  Widget _buildStudiesTab() {
    final studies = widget.controller.studies;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'دراسات المنظومات الشمسية',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              ElevatedButton.icon(
                onPressed: _openCreateStudyDialog,
                icon: const Icon(Icons.add),
                label: const Text('دراسة جديدة'),
              ),
            ],
          ),
        ),
        Expanded(
          child: studies.isEmpty
              ? const Center(child: Text('لا توجد دراسات محفوظة بعد.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: studies.length,
                  itemBuilder: (context, index) {
                    final study = studies[index];
                    return Card(
                      child: ListTile(
                        title: Text(study.title),
                        subtitle: Text(
                          'النوع: ${study.studyType} • التقدير: ${study.estimatedTotal.toStringAsFixed(0)}',
                        ),
                        trailing: TextButton.icon(
                          onPressed: () => _openSubmitOrderSheet(study: study),
                          icon: const Icon(Icons.receipt_long),
                          label: const Text('إرسال فاتورة'),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildOrdersTab() {
    final orders = widget.controller.orders.where((o) {
      final q = _orderQuery.toLowerCase();
      final matchQuery = q.isEmpty ||
          o.id.toLowerCase().contains(q) ||
          o.storeName.toLowerCase().contains(q) ||
          o.requesterName.toLowerCase().contains(q);
      final matchStatus =
          _orderStatusFilter == 'all' || o.status.name == _orderStatusFilter;
      return matchQuery && matchStatus;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _orderSearchController,
                  decoration: const InputDecoration(
                    hintText: 'بحث برقم الفاتورة أو المتجر أو مقدم الطلب...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _orderQuery = v.trim()),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _openSubmitOrderSheet(),
                icon: const Icon(Icons.add),
                label: const Text('فاتورة شراء'),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('الكل'),
                selected: _orderStatusFilter == 'all',
                onSelected: (_) => setState(() => _orderStatusFilter = 'all'),
              ),
              ...OrderStatus.values.map(
                (st) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(_statusLabel(st)),
                    selected: _orderStatusFilter == st.name,
                    onSelected: (_) =>
                        setState(() => _orderStatusFilter = st.name),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: orders.isEmpty
              ? const Center(child: Text('لا توجد فواتير أو طلبات مطابقة.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: orders.length,
                  itemBuilder: (context, index) {
                    final order = orders[index];
                    return Card(
                      child: ListTile(
                        title: Text('${order.storeName} • ${order.id}'),
                        subtitle: Text(
                          'مقدم الطلب: ${order.requesterName} • الإجمالي: ${order.totalAmount.toStringAsFixed(0)} • الحالة: ${_statusLabel(order.status)}',
                        ),
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: Text('تفاصيل الفاتورة ${order.id}'),
                              content: Text(
                                'المتجر: ${order.storeName}\n'
                                'مقدم الطلب: ${order.requesterName}\n'
                                'الإجمالي: ${order.totalAmount.toStringAsFixed(0)}\n'
                                'الحالة: ${_statusLabel(order.status)}',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('إغلاق'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildUsersTab() {
    if (!widget.controller.canManageUsers()) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'عذراً، إدارة المستخدمين والصلاحيات مقتصرة على مدير النظام (Admin).',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final users = widget.controller.users.where((u) {
      final q = _userQuery.toLowerCase();
      final matchQuery = q.isEmpty ||
          u.name.toLowerCase().contains(q) ||
          u.phoneOrEmail.toLowerCase().contains(q) ||
          u.role.toLowerCase().contains(q);
      final matchStatus = _userStatusFilter == 'all' ||
          (_userStatusFilter == 'active' && u.isActive) ||
          (_userStatusFilter == 'inactive' && !u.isActive);
      return matchQuery && matchStatus;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _userSearchController,
            decoration: const InputDecoration(
              hintText: 'بحث باسم المستخدم أو رقم الهاتف أو الدور...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _userQuery = v.trim()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('الكل'),
                selected: _userStatusFilter == 'all',
                onSelected: (_) => setState(() => _userStatusFilter = 'all'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('نشط'),
                selected: _userStatusFilter == 'active',
                onSelected: (_) => setState(() => _userStatusFilter = 'active'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('موقوف'),
                selected: _userStatusFilter == 'inactive',
                onSelected: (_) =>
                    setState(() => _userStatusFilter = 'inactive'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: users.length,
            itemBuilder: (context, index) {
              final user = users[index];
              return Card(
                child: ListTile(
                  title: Text(user.name),
                  subtitle: Text(
                    '${user.phoneOrEmail} • الدور: ${user.role}${user.storeId != null ? ' • متجر: ${user.storeId}' : ''}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.security),
                    tooltip: 'تعديل الصلاحيات',
                    onPressed: () => _openUserPermissionDialog(user),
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
    final tabs = [
      _buildOverviewTab(),
      _buildStoresTab(),
      _buildStudiesTab(),
      _buildOrdersTab(),
      _buildUsersTab(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('منصة إدارة سام - Sam Energy'),
              actions: [
                if (widget.auditService != null &&
                    widget.controller.canManageUsers())
                  IconButton(
                    icon: const Icon(Icons.history),
                    tooltip: 'سجل العمليات',
                    onPressed: _openAuditLogScreen,
                  ),
                if (widget.controller.lastError != null)
                  IconButton(
                    icon: const Icon(Icons.error_outline, color: Colors.amber),
                    tooltip: 'عرض آخر رسالة خطأ',
                    onPressed: () => _showControllerErrorIfAny(),
                  ),
                if (widget.onLogout != null)
                  IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'تسجيل الخروج',
                    onPressed: widget.onLogout,
                  ),
              ],
            ),
            body: widget.controller.isLoading
                ? const Center(child: CircularProgressIndicator())
                : tabs[_selectedIndex],
            floatingActionButton:
                (_selectedIndex == 4 && widget.controller.canManageUsers())
                    ? FloatingActionButton.extended(
                        onPressed: _openCreateUserDialog,
                        icon: const Icon(Icons.person_add),
                        label: const Text('إضافة مستخدم'),
                      )
                    : null,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  label: 'الرئيسية',
                ),
                NavigationDestination(
                  icon: Icon(Icons.storefront_outlined),
                  label: 'المتاجر',
                ),
                NavigationDestination(
                  icon: Icon(Icons.solar_power_outlined),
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
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;

  const _StatCard({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 110,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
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
