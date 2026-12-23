import '../controllers/app_workspace_controller.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';

class SamCalculatorBridge {
  final AppWorkspaceController controller;
  String? lastBridgeError;

  SamCalculatorBridge({required this.controller});

  bool canUseCalculator() {
    final user = controller.currentAdmin;
    if (user == null) {
      lastBridgeError = 'يجب تسجيل الدخول بحساب فعّال لاستخدام الحاسبة.';
      return false;
    }
    if (!user.isActive) {
      lastBridgeError = 'حسابك موقوف حالياً ولا يمكنك إجراء دراسات.';
      return false;
    }
    final allowed = user.isAdminOrAbove ||
        user.hasPermission('create_study') ||
        user.role == 'supervisor' ||
        user.role == 'user' ||
        user.role == 'customer';
    if (!allowed) {
      lastBridgeError = 'عذراً، لا تملك صلاحية عمل أو حفظ الدراسات.';
      return false;
    }
    lastBridgeError = null;
    return true;
  }

  bool canSubmitOrder() {
    final user = controller.currentAdmin;
    if (user == null) {
      lastBridgeError = 'يجب تسجيل الدخول لإرسال فاتورة الشراء.';
      return false;
    }
    if (!user.isActive) {
      lastBridgeError = 'حسابك موقوف حالياً ولا يمكنك إرسال فواتير الشراء.';
      return false;
    }
    final allowed = user.canManageOrders() ||
        user.hasPermission('submit_order') ||
        user.role == 'user' ||
        user.role == 'customer';
    if (!allowed) {
      lastBridgeError = 'عذراً، لا تملك صلاحية إرسال فاتورة الشراء.';
      return false;
    }
    lastBridgeError = null;
    return true;
  }

  bool canManageStoreCatalog(String storeId) {
    final user = controller.currentAdmin;
    if (user == null || !user.isActive) {
      lastBridgeError = 'عذراً، لا تملك صلاحية إدارة المنتجات أو الأسعار.';
      return false;
    }
    if (user.role == 'user' || user.role == 'customer') {
      lastBridgeError =
          'عذراً، هذا الحساب يتيح الاطلاع على المتاجر وإرسال الفواتير فقط دون تعديل الأسعار أو المنتجات.';
      return false;
    }
    final allowed = user.canManageStoreProducts(storeId);
    if (!allowed) {
      lastBridgeError =
          'عذراً، يمكنك إدارة منتجات وأسعار متجرك المخصص فقط ولا يحق لك الوصول لمتاجر أخرى.';
      return false;
    }
    lastBridgeError = null;
    return true;
  }

  ProjectStudyModel? recordStudyFromCalculator({
    required String title,
    required String studyType,
    required double estimatedTotal,
    required String summaryNotes,
  }) {
    if (!canUseCalculator()) return null;

    final study = ProjectStudyModel(
      id: 'study_${DateTime.now().microsecondsSinceEpoch}',
      title: title.trim().isEmpty ? 'دراسة منظومة شمسية' : title.trim(),
      studyType: studyType.trim().isEmpty ? 'منزلية' : studyType.trim(),
      estimatedTotal: estimatedTotal,
      notes: summaryNotes.trim(),
      createdAt: DateTime.now(),
    );
    controller.addStudy(study);
    return study;
  }

  OrderModel? submitOrderFromCalculator({
    required StoreModel store,
    required ProjectStudyModel study,
    required double amount,
    required String customerName,
    required String customerPhone,
    String notes = '',
  }) {
    return submitInvoiceOrder(
      store: store,
      study: study,
      amount: amount,
      customerName: customerName,
      customerPhone: customerPhone,
      notes: notes,
    );
  }

  OrderModel? submitInvoiceOrder({
    required StoreModel store,
    required ProjectStudyModel study,
    required double amount,
    required String customerName,
    required String customerPhone,
    String notes = '',
  }) {
    if (!canSubmitOrder()) return null;

    final requester = customerName.trim().isNotEmpty
        ? customerName.trim()
        : (controller.currentAdmin?.name ?? 'عميل');

    final order = OrderModel(
      id: 'ord_${DateTime.now().microsecondsSinceEpoch}',
      storeId: store.id,
      storeName: store.name,
      requesterName: requester,
      linkedStudyId: study.id,
      totalAmount: amount,
      status: OrderStatus.pending,
      createdAt: DateTime.now(),
    );
    controller.addOrder(order);
    return order;
  }
}
