// المسار: admin_sam/lib/services/sam_calculator_bridge.dart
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
    final allowed = user.canCreateStudy();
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
    final allowed = user.canSubmitInvoiceOrder();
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
    if (user.role == 'user') {
      lastBridgeError =
          'عذراً، دور المستخدم يتيح الاطلاع على المتاجر وإرسال الفواتير فقط دون تعديل الأسعار أو المنتجات.';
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
      studyType: studyType.trim().isEmpty ? 'home' : studyType.trim(),
      estimatedTotal: estimatedTotal < 0 ? 0.0 : estimatedTotal,
      notes: summaryNotes.trim(),
      createdAt: DateTime.now(),
    );
    final saved = controller.addOrUpdateStudy(study);
    if (!saved) {
      lastBridgeError = controller.lastError ?? 'تعذر حفظ الدراسة.';
      return null;
    }
    lastBridgeError = null;
    return study;
  }

  OrderModel? submitInvoiceOrder({
    required StoreModel store,
    required String requesterName,
    required double totalAmount,
    String? linkedStudyId,
  }) {
    if (!canSubmitOrder()) return null;

    if (!store.isActive) {
      lastBridgeError = 'هذا المتجر موقوف حالياً ولا يستقبل طلبات جديدة.';
      return null;
    }

    final cleanStudyId = (linkedStudyId ?? '').trim();
    final normalizedStudyId = cleanStudyId.isEmpty ? null : cleanStudyId;

    if (normalizedStudyId != null) {
      final duplicate = controller.findPendingOrderForStudyAndStore(
        studyId: normalizedStudyId,
        storeId: store.id,
      );
      if (duplicate != null) {
        lastBridgeError = null;
        return duplicate;
      }
    }

    final actorName = requesterName.trim().isNotEmpty
        ? requesterName.trim()
        : (controller.currentAdmin?.name.trim().isNotEmpty == true
            ? controller.currentAdmin!.name.trim()
            : 'مستخدم سام إنرجي');

    final order = OrderModel(
      id: 'ord_${DateTime.now().microsecondsSinceEpoch}',
      storeId: store.id,
      storeName: store.name,
      requesterName: actorName,
      linkedStudyId: normalizedStudyId,
      totalAmount: totalAmount < 0 ? 0.0 : totalAmount,
      status: OrderStatus.pending,
      createdAt: DateTime.now(),
    );
    final created = controller.createOrder(order);
    if (!created) {
      lastBridgeError = controller.lastError ?? 'تعذر إرسال فاتورة الشراء.';
      return null;
    }
    lastBridgeError = null;
    return order;
  }
}

