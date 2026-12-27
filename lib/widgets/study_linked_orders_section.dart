import 'package:flutter/material.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';

class StudyLinkedOrdersSection extends StatelessWidget {
  final ProjectStudyModel study;
  final List<OrderModel> allOrders;
  final VoidCallback onAddOrderPressed;
  final void Function(OrderModel order)? onOrderTap;
  final String Function(OrderStatus status) statusLabelBuilder;

  const StudyLinkedOrdersSection({
    super.key,
    required this.study,
    required this.allOrders,
    required this.onAddOrderPressed,
    this.onOrderTap,
    required this.statusLabelBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final linkedOrders =
        allOrders.where((order) => order.linkedStudyId == study.id).toList();

    final totalOrdersAmount = linkedOrders.fold<double>(
      0.0,
      (sum, order) => sum + order.totalAmount,
    );

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الطلبات المرفوعة من هذه الدراسة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'عدد الطلبات: ${linkedOrders.length} • إجمالي الطلبات: ${totalOrdersAmount.toStringAsFixed(0)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: onAddOrderPressed,
                  icon: const Icon(Icons.add_shopping_cart, size: 18),
                  label: const Text('رفع طلب'),
                ),
              ],
            ),
            const Divider(height: 20),
            if (linkedOrders.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'لم يتم رفع أي طلب إلى المتاجر من هذه الدراسة حتى الآن.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: linkedOrders.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final order = linkedOrders[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: onOrderTap != null ? () => onOrderTap!(order) : null,
                    leading: const Icon(Icons.storefront),
                    title: Text('طلب #${order.id} — ${order.storeName}'),
                    subtitle: Text(
                      'المقدّم: ${order.requesterName} • القيمة: ${order.totalAmount.toStringAsFixed(0)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(
                          label: Text(statusLabelBuilder(order.status)),
                        ),
                        if (onOrderTap != null) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_left),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
