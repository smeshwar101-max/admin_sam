import 'package:flutter/material.dart';
import '../controllers/app_workspace_controller.dart';
import '../models/store_model.dart';
import '../services/sam_calculator_bridge.dart';

class StoreProductItem {
  final String id;
  final String storeId;
  final String name;
  final double price;
  final int stock;

  const StoreProductItem({
    required this.id,
    required this.storeId,
    required this.name,
    required this.price,
    required this.stock,
  });

  StoreProductItem copyWith({
    String? id,
    String? storeId,
    String? name,
    double? price,
    int? stock,
  }) {
    return StoreProductItem(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      name: name ?? this.name,
      price: price ?? this.price,
      stock: stock ?? this.stock,
    );
  }
}

class StoreCatalogManagementScreen extends StatefulWidget {
  final AppWorkspaceController controller;
  final StoreModel store;
  final List<StoreProductItem> initialProducts;

  const StoreCatalogManagementScreen({
    super.key,
    required this.controller,
    required this.store,
    this.initialProducts = const [],
  });

  @override
  State<StoreCatalogManagementScreen> createState() =>
      _StoreCatalogManagementScreenState();
}

class _StoreCatalogManagementScreenState
    extends State<StoreCatalogManagementScreen> {
  late final SamCalculatorBridge _bridge;
  late List<StoreProductItem> _products;

  @override
  void initState() {
    super.initState();
    _bridge = SamCalculatorBridge(controller: widget.controller);
    _products = List<StoreProductItem>.from(widget.initialProducts);
  }

  bool get _canEditThisStore =>
      _bridge.canManageStoreCatalog(widget.store.id);

  void _notifyDenied([String? overrideMsg]) {
    final message = overrideMsg ??
        _bridge.lastBridgeError ??
        'عذراً، لا تملك صلاحية تعديل منتجات أو أسعار هذا المتجر.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openProductForm({StoreProductItem? existing}) async {
    if (!_canEditThisStore) {
      _notifyDenied();
      return;
    }

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final priceCtrl = TextEditingController(
      text: existing != null ? existing.price.toStringAsFixed(0) : '',
    );
    final stockCtrl = TextEditingController(
      text: existing != null ? existing.stock.toString() : '10',
    );
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(existing == null
              ? 'إضافة منتج إلى ${widget.store.name}'
              : 'تعديل منتج / سعر في ${widget.store.name}'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المنتج',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'أدخل اسم المنتج' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'سعر المنتج',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || n < 0) return 'أدخل سعراً صحيحاً';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: stockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الكمية المتوفرة',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null || n < 0) return 'أدخل كمية صحيحة';
                    return null;
                  },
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
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      final item = StoreProductItem(
        id: existing?.id ?? 'prd_${DateTime.now().millisecondsSinceEpoch}',
        storeId: widget.store.id,
        name: nameCtrl.text.trim(),
        price: double.parse(priceCtrl.text.trim()),
        stock: int.parse(stockCtrl.text.trim()),
      );

      setState(() {
        if (existing != null) {
          final idx = _products.indexWhere((p) => p.id == existing.id);
          if (idx != -1) _products[idx] = item;
        } else {
          _products.insert(0, item);
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ بيانات المنتج والسعر بنجاح.')),
      );
    }

    nameCtrl.dispose();
    priceCtrl.dispose();
    stockCtrl.dispose();
  }

  void _deleteProduct(StoreProductItem item) {
    if (!_canEditThisStore) {
      _notifyDenied();
      return;
    }
    setState(() {
      _products.removeWhere((p) => p.id == item.id);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم حذف المنتج: ${item.name}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = widget.controller.currentAdmin;
    final canView = admin != null && admin.canViewStore(widget.store.id);

    if (!canView) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('تنبيه الصلاحيات')),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'عذراً، لا تملك صلاحية الاطلاع على هذا المتجر.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('منتجات ${widget.store.name}'),
        ),
        floatingActionButton: _canEditThisStore
            ? FloatingActionButton.extended(
                onPressed: () => _openProductForm(),
                icon: const Icon(Icons.add),
                label: const Text('إضافة منتج'),
              )
            : null,
        body: _products.isEmpty
            ? const Center(
                child: Text('لا توجد منتجات مسجلة لهذا المتجر حالياً.'),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _products.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = _products[index];
                  return Card(
                    child: ListTile(
                      title: Text(item.name),
                      subtitle: Text(
                        'السعر: ${item.price.toStringAsFixed(0)} | الكمية: ${item.stock}',
                      ),
                      trailing: _canEditThisStore
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit),
                                  tooltip: 'تعديل المنتج والسعر',
                                  onPressed: () => _openProductForm(existing: item),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'حذف المنتج',
                                  onPressed: () => _deleteProduct(item),
                                ),
                              ],
                            )
                          : const Chip(label: Text('عرض فقط')),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
