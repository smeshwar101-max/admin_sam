import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/order_model.dart';

class OrderDetailsDialog extends StatefulWidget {
  final OrderModel order;
  final String Function(OrderStatus status) statusLabelBuilder;
  final bool canChangeStatus;
  final ValueChanged<OrderStatus>? onStatusChanged;

  const OrderDetailsDialog({
    super.key,
    required this.order,
    required this.statusLabelBuilder,
    this.canChangeStatus = true,
    this.onStatusChanged,
  });

  @override
  State<OrderDetailsDialog> createState() => _OrderDetailsDialogState();
}

class _OrderDetailsDialogState extends State<OrderDetailsDialog> {
  late OrderStatus _selectedStatus;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.order.status;
  }

  String _formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y/$m/$d $hh:$mm';
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(value),
          ),
        ],
      ),
    );
  }

  void _applyStatusAndClose() {
    if (widget.canChangeStatus &&
        widget.onStatusChanged != null &&
        _selectedStatus != widget.order.status) {
      widget.onStatusChanged!(_selectedStatus);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final allowEditing =
        widget.canChangeStatus && widget.onStatusChanged != null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.receipt_long),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'تفاصيل الطلب #${widget.order.id}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _detailRow(context, 'رقم الطلب:', widget.order.id),
                _detailRow(context, 'المتجر:', widget.order.storeName),
                _detailRow(context, 'مقدّم الطلب:', widget.order.requesterName),
                _detailRow(
                  context,
                  'رقم الدراسة:',
                  widget.order.linkedStudyId ?? 'غير مرتبط بدراسة',
                ),
                _detailRow(
                  context,
                  'قيمة الطلب:',
                  widget.order.totalAmount.toStringAsFixed(0),
                ),
                _detailRow(
                  context,
                  'تاريخ الإنشاء:',
                  _formatDateTime(widget.order.createdAt),
                ),
                const SizedBox(height: 10),
                if (allowEditing)
                  DropdownButtonFormField<OrderStatus>(
                    value: _selectedStatus,
                    decoration: const InputDecoration(
                      labelText: 'حالة الطلب',
                      border: OutlineInputBorder(),
                    ),
                    items: OrderStatus.values.map((status) {
                      return DropdownMenuItem<OrderStatus>(
                        value: status,
                        child: Text(widget.statusLabelBuilder(status)),
                      );
                    }).toList(),
                    onChanged: (newStatus) {
                      if (newStatus != null) {
                        setState(() => _selectedStatus = newStatus);
                      }
                    },
                  )
                else
                  _detailRow(
                    context,
                    'حالة الطلب:',
                    widget.statusLabelBuilder(widget.order.status),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.order.id));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('تم نسخ رقم الطلب #${widget.order.id}')),
              );
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('نسخ الرقم'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
          if (allowEditing)
            ElevatedButton(
              onPressed: _applyStatusAndClose,
              child: const Text('حفظ الحالة'),
            ),
        ],
      ),
    );
  }
}
