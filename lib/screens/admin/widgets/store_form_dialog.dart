import 'package:flutter/material.dart';
import '../../../models/store_model.dart';

class StoreFormDialog extends StatefulWidget {
  final StoreModel? store;

  const StoreFormDialog({
    super.key,
    this.store,
  });

  @override
  State<StoreFormDialog> createState() => _StoreFormDialogState();
}

class _StoreFormDialogState extends State<StoreFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _cityController;
  late final TextEditingController _managerController;
  late bool _isActive;

  bool get _isEditing => widget.store != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.store?.name ?? '');
    _cityController =
        TextEditingController(text: widget.store?.cityOrBranch ?? '');
    _managerController =
        TextEditingController(text: widget.store?.managerName ?? '');
    _isActive = widget.store?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _managerController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    final cityOrBranch = _cityController.text.trim();
    final managerName = _managerController.text.trim();

    final result = _isEditing
        ? widget.store!.copyWith(
            name: name,
            cityOrBranch: cityOrBranch,
            managerName: managerName,
            isActive: _isActive,
          )
        : StoreModel(
            id: 's_${DateTime.now().millisecondsSinceEpoch}',
            name: name,
            cityOrBranch: cityOrBranch,
            managerName: managerName,
            isActive: _isActive,
            ordersCount: 0,
          );

    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(_isEditing ? 'تعديل بيانات المتجر' : 'إضافة متجر جديد'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم المتجر',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى إدخال اسم المتجر';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cityController,
                    decoration: const InputDecoration(
                      labelText: 'المدينة أو الفرع',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى تحديد المدينة أو الفرع';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _managerController,
                    decoration: const InputDecoration(
                      labelText: 'اسم المسؤول / مدير المتجر',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى إدخال اسم المسؤول';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('حالة المتجر'),
                    subtitle: Text(
                      _isActive
                          ? 'نشط ومتاح لاستقبال الطلبات'
                          : 'موقوف مؤقتاً عن استقبال الطلبات',
                    ),
                    value: _isActive,
                    onChanged: (val) => setState(() => _isActive = val),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: _submit,
            child: Text(_isEditing ? 'حفظ التعديلات' : 'إضافة المتجر'),
          ),
        ],
      ),
    );
  }
}
