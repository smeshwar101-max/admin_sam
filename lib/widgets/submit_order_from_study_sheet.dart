import 'package:flutter/material.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';

class SubmitOrderFromStudySheet extends StatefulWidget {
  final ProjectStudyModel study;
  final List<StoreModel> availableStores;
  final List<OrderModel> existingOrders;
  final String requesterName;
  final bool canSubmitOrder;

  const SubmitOrderFromStudySheet({
    super.key,
    required this.study,
    required this.availableStores,
    required this.existingOrders,
    required this.requesterName,
    this.canSubmitOrder = true,
  });

  @override
  State<SubmitOrderFromStudySheet> createState() =>
      _SubmitOrderFromStudySheetState();
}

class _SubmitOrderFromStudySheetState
    extends State<SubmitOrderFromStudySheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;

  late final List<StoreModel> _activeStores;
  String? _selectedStoreId;

  @override
  void initState() {
    super.initState();
    _activeStores =
        widget.availableStores.where((store) => store.isActive).toList();
    if (_activeStores.isNotEmpty) {
      _selectedStoreId = _activeStores.first.id;
    }
    _amountController = TextEditingController(
      text: widget.study.estimatedTotal > 0
          ? widget.study.estimatedTotal.toStringAsFixed(0)
          : '',
    );
    _notesController = TextEditingController(text: widget.study.notes);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  OrderModel? get _duplicatePendingOrder {
    final storeId = _selectedStoreId;
    if (storeId == null) return null;

    for (final order in widget.existingOrders) {
      if (order.linkedStudyId == widget.study.id &&
          order.storeId == storeId &&
          order.status == OrderStatus.pending) {
        return order;
      }
    }
    return null;
  }

  Future<bool> _confirmIfDuplicatePending(OrderModel pendingOrder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('يوجد طلب معلق مسبقاً'),
          content: Text(
            'يوجد بالفعل طلب قيد الانتظار رقم #${pendingOrder.id} '
            'لنفس الدراسة (${widget.study.title}) لدى ${pendingOrder.storeName} '
            'بقيمة ${pendingOrder.totalAmount.toStringAsFixed(0)}.\n\n'
            'هل تريد رفع طلب جديد إضافي رغم وجود الطلب المعلّق؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('رفع طلب جديد'),
            ),
          ],
        ),
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _submitOrder() async {
    if (!widget.canSubmitOrder) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('عذراً، لا تملك صلاحية إرسال فاتورة الشراء.'),
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    if (_selectedStoreId == null) return;

    final pendingOrder = _duplicatePendingOrder;
    if (pendingOrder != null) {
      final shouldProceed = await _confirmIfDuplicatePending(pendingOrder);
      if (!shouldProceed || !mounted) return;
    }

    final selectedStore =
        _activeStores.firstWhere((s) => s.id == _selectedStoreId);
    final parsedAmount =
        double.tryParse(_amountController.text.trim()) ?? 0.0;

    final order = OrderModel(
      id: 'ORD-${DateTime.now().millisecondsSinceEpoch}',
      storeId: selectedStore.id,
      storeName: selectedStore.name,
      requesterName: widget.requesterName,
      linkedStudyId: widget.study.id,
      totalAmount: parsedAmount,
      status: OrderStatus.pending,
      createdAt: DateTime.now(),
    );

    if (!mounted) return;
    Navigator.of(context).pop(order);
  }

  @override
  Widget build(BuildContext context) {
    final pendingOrder = _duplicatePendingOrder;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'رفع فاتورة من الدراسة: ${widget.study.title}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'رقم الدراسة: ${widget.study.id} • النوع: ${widget.study.studyType}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                if (!widget.canSubmitOrder)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      'عذراً، لا تملك صلاحية إرسال فاتورة الشراء.',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                if (_activeStores.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'لا توجد متاجر نشطة متاحة حالياً لرفع الفاتورة.',
                      style: TextStyle(color: Colors.red),
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    value: _selectedStoreId,
                    decoration: const InputDecoration(
                      labelText: 'اختر المتجر',
                      border: OutlineInputBorder(),
                    ),
                    items: _activeStores.map((store) {
                      return DropdownMenuItem<String>(
                        value: store.id,
                        child: Text('${store.name} (${store.cityOrBranch})'),
                      );
                    }).toList(),
                    onChanged: (val) => setState(() => _selectedStoreId = val),
                    validator: (val) =>
                        val == null ? 'يرجى اختيار متجر' : null,
                  ),
                if (pendingOrder != null) ...[
                  const SizedBox(height: 10),
                  Card(
                    color: Colors.amber.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: Colors.orange),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'يوجد طلب معلق سابق (#${pendingOrder.id}) لهذا المتجر من نفس الدراسة بقيمة ${pendingOrder.totalAmount.toStringAsFixed(0)}.',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'قيمة الفاتورة التقديرية',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    final numVal = double.tryParse(val?.trim() ?? '');
                    if (numVal == null || numVal <= 0) {
                      return 'يرجى إدخال قيمة صحيحة أكبر من صفر';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات الفاتورة أو الأصناف (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: (_activeStores.isEmpty || !widget.canSubmitOrder)
                      ? null
                      : _submitOrder,
                  icon: const Icon(Icons.send),
                  label: const Text('تأكيد وإرسال الفاتورة للمتجر'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
