import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/admin_user_model.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';

class ExcelExportService {
  static Future<String> exportUsers(List<AdminUserModel> users) async {
    final excel = Excel.createExcel();
    const sheetName = 'المستخدمون';
    final sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    sheet.appendRow([
      TextCellValue('المعرف'),
      TextCellValue('الاسم'),
      TextCellValue('الهاتف أو البريد'),
      TextCellValue('الدور'),
      TextCellValue('الحالة'),
      TextCellValue('الصلاحيات'),
    ]);

    for (final user in users) {
      sheet.appendRow([
        TextCellValue(user.id),
        TextCellValue(user.name),
        TextCellValue(user.phoneOrEmail),
        TextCellValue(user.role),
        TextCellValue(user.isActive ? 'نشط' : 'موقوف'),
        TextCellValue(user.permissions.join('، ')),
      ]);
    }

    return _saveAndShare(excel, 'SamEnergy_تقرير_المستخدمين');
  }

  static Future<String> exportStores(List<StoreModel> stores) async {
    final excel = Excel.createExcel();
    const sheetName = 'المتاجر';
    final sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    sheet.appendRow([
      TextCellValue('المعرف'),
      TextCellValue('اسم المتجر'),
      TextCellValue('المدينة أو الفرع'),
      TextCellValue('المسؤول'),
      TextCellValue('الحالة'),
      TextCellValue('عدد الطلبات'),
    ]);

    for (final store in stores) {
      sheet.appendRow([
        TextCellValue(store.id),
        TextCellValue(store.name),
        TextCellValue(store.cityOrBranch),
        TextCellValue(store.managerName),
        TextCellValue(store.isActive ? 'نشط' : 'موقوف'),
        IntCellValue(store.ordersCount),
      ]);
    }

    return _saveAndShare(excel, 'SamEnergy_تقرير_المتاجر');
  }

  static Future<String> exportOrders(
    List<OrderModel> orders,
    String Function(OrderStatus) statusLabelBuilder,
  ) async {
    final excel = Excel.createExcel();
    const sheetName = 'الطلبات';
    final sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    sheet.appendRow([
      TextCellValue('رقم الطلب'),
      TextCellValue('المتجر'),
      TextCellValue('مقدّم الطلب'),
      TextCellValue('رقم الدراسة المرتبطة'),
      TextCellValue('الإجمالي'),
      TextCellValue('الحالة'),
      TextCellValue('تاريخ الإنشاء'),
    ]);

    for (final order in orders) {
      sheet.appendRow([
        TextCellValue(order.id),
        TextCellValue(order.storeName),
        TextCellValue(order.requesterName),
        TextCellValue(order.linkedStudyId ?? '-'),
        DoubleCellValue(order.totalAmount),
        TextCellValue(statusLabelBuilder(order.status)),
        TextCellValue(order.createdAt.toIso8601String()),
      ]);
    }

    return _saveAndShare(excel, 'SamEnergy_تقرير_الطلبات');
  }

  static Future<String> exportStudies(
    List<ProjectStudyModel> studies, {
    List<OrderModel> orders = const [],
  }) async {
    final excel = Excel.createExcel();
    const sheetName = 'دراسات_المشاريع';
    final sheet = excel[sheetName];
    excel.setDefaultSheet(sheetName);

    sheet.appendRow([
      TextCellValue('رقم الدراسة'),
      TextCellValue('اسم الدراسة أو المشروع'),
      TextCellValue('نوع الدراسة'),
      TextCellValue('الإجمالي التقديري'),
      TextCellValue('عدد الطلبات المرتبطة'),
      TextCellValue('إجمالي قيمة الطلبات'),
      TextCellValue('الملاحظات'),
    ]);

    for (final study in studies) {
      final linkedOrders =
          orders.where((o) => o.linkedStudyId == study.id).toList();
      final linkedOrdersTotal = linkedOrders.fold<double>(
        0.0,
        (sum, o) => sum + o.totalAmount,
      );

      sheet.appendRow([
        TextCellValue(study.id),
        TextCellValue(study.title),
        TextCellValue(study.studyType),
        DoubleCellValue(study.estimatedTotal),
        IntCellValue(linkedOrders.length),
        DoubleCellValue(linkedOrdersTotal),
        TextCellValue(study.notes),
      ]);
    }

    return _saveAndShare(excel, 'SamEnergy_تقرير_دراسات_المشاريع');
  }

  static Future<String> _saveAndShare(Excel excel, String baseName) async {
    final bytes = excel.encode();
    if (bytes == null) {
      throw Exception('تعذر إنشاء ملف Excel');
    }

    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final filePath = '${dir.path}/${baseName}_$timestamp.xlsx';
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [XFile(filePath)],
      text: baseName,
    );

    return filePath;
  }
}
