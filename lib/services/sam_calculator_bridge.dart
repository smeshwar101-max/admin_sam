import '../controllers/app_workspace_controller.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';

class SamCalculatorBridge {
  final AppWorkspaceController controller;

  const SamCalculatorBridge({required this.controller});

  bool canUseCalculator() {
    final user = controller.currentAdmin;
    if (user == null || !user.isActive) return false;
    return user.role == 'admin' ||
        user.hasPermission('create_study') ||
        user.hasPermission('calc_home') ||
        user.hasPermission('calc_factory') ||
        user.hasPermission('calc_pump');
  }

  bool canSubmitOrder() {
    final user = controller.currentAdmin;
    if (user == null || !user.isActive) return false;
    return user.role == 'admin' ||
        user.hasPermission('submit_order') ||
        user.hasPermission('create_invoice') ||
        user.hasPermission('manage_orders');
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
    controller.addOrUpdateStudy(study);
    return study;
  }

  OrderModel? submitInvoiceOrder({
    required StoreModel store,
    required String requesterName,
    required double totalAmount,
    String? linkedStudyId,
  }) {
    if (!canSubmitOrder()) return null;

    if (linkedStudyId != null && linkedStudyId.isNotEmpty) {
      final duplicate = controller.findPendingOrderForStudyAndStore(
        studyId: linkedStudyId,
        storeId: store.id,
      );
      if (duplicate != null) {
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
      linkedStudyId: linkedStudyId,
      totalAmount: totalAmount < 0 ? 0.0 : totalAmount,
      status: OrderStatus.pending,
      createdAt: DateTime.now(),
    );
    controller.createOrder(order);
    return order;
  }
}
