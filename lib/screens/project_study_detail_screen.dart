import 'package:flutter/material.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';
import '../widgets/order_details_dialog.dart';
import '../widgets/sam_brand_logo.dart';
import '../widgets/study_linked_orders_section.dart';
import '../widgets/submit_order_from_study_sheet.dart';

class ProjectStudyDetailScreen extends StatelessWidget {
  final ProjectStudyModel study;
  final List<StoreModel> stores;
  final List<OrderModel> orders;
  final String currentUserName;
  final void Function(OrderModel newOrder) onOrderCreated;
  final void Function(String orderId, OrderStatus newStatus)? onOrderStatusChanged;

  const ProjectStudyDetailScreen({
    super.key,
    required this.study,
    required this.stores,
    required this.orders,
    required this.currentUserName,
    required this.onOrderCreated,
    this.onOrderStatusChanged,
  });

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

  Future<void> _openSubmitOrderSheet(BuildContext context) async {
    final createdOrder = await showModalBottomSheet<OrderModel>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SubmitOrderFromStudySheet(
        study: study,
        availableStores: stores,
        existingOrders: orders,
        requesterName: currentUserName,
      ),
    );

    if (createdOrder != null && context.mounted) {
      onOrderCreated(createdOrder);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم رفع الطلب #${createdOrder.id} إلى ${createdOrder.storeName}',
          ),
        ),
      );
    }
  }

  void _openOrderDetailsDialog(BuildContext context, OrderModel order) {
    showDialog<void>(
      context: context,
      builder: (_) => OrderDetailsDialog(
        order: order,
        statusLabelBuilder: _statusLabel,
        canChangeStatus: onOrderStatusChanged != null,
        onStatusChanged: onOrderStatusChanged == null
            ? null
            : (newStatus) {
                onOrderStatusChanged!(order.id, newStatus);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم تحديث حالة الطلب #${order.id} إلى ${_statusLabel(newStatus)}',
                    ),
                  ),
                );
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: SamBrandLogo(
            size: 32,
            title: 'تفاصيل الدراسة: ${study.title}',
            subtitle: 'Sam Energy',
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      study.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('رقم الدراسة: ${study.id} • النوع: ${study.studyType}'),
                    Text(
                      'الإجمالي التقديري للدراسة: ${study.estimatedTotal.toStringAsFixed(0)}',
                    ),
                    if (study.notes.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('ملاحظات الدراسة: ${study.notes}'),
                    ],
                  ],
                ),
              ),
            ),
            StudyLinkedOrdersSection(
              study: study,
              allOrders: orders,
              onAddOrderPressed: () => _openSubmitOrderSheet(context),
              onOrderTap: (order) => _openOrderDetailsDialog(context, order),
              statusLabelBuilder: _statusLabel,
            ),
          ],
        ),
      ),
    );
  }
}
