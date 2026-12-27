import 'package:flutter/material.dart';
import '../controllers/bootstrap_debug_controller.dart';

Future<void> runBootstrapDebug(
  BuildContext context,
  String token, {
  BootstrapDebugController? controller,
  void Function(List<dynamic> stores, List<dynamic> studies, List<dynamic> orders)? onLoaded,
}) async {
  final activeController = controller ?? BootstrapDebugController();
  final result = await activeController.loadWorkspace(token);

  if (!context.mounted) return;

  if (!result.isOk) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.errorMessage ?? 'خطأ غير معروف (${result.statusCode})'),
        backgroundColor: Colors.red.shade700,
      ),
    );
    return;
  }

  onLoaded?.call(result.stores, result.studies, result.orders);

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'تم الجلب (${result.statusCode}) — المتاجر: ${result.stores.length}، الدراسات: ${result.studies.length}، الفواتير: ${result.orders.length}',
      ),
    ),
  );
}
