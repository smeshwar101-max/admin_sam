import 'package:flutter/material.dart';
import '../../../controllers/app_workspace_controller.dart';

class BootstrapDiagnosticsBanner extends StatelessWidget {
  final AppWorkspaceController controller;

  const BootstrapDiagnosticsBanner({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final rawError = controller.lastError?.trim() ?? '';
    final hasError = rawError.isNotEmpty;
    final isAllEmpty = !controller.isLoading &&
        controller.stores.isEmpty &&
        controller.studies.isEmpty &&
        controller.orders.isEmpty;

    if (!hasError && !isAllEmpty) {
      return const SizedBox.shrink();
    }

    final bgColor = hasError ? const Color(0xFFFFF3CD) : const Color(0xFFE8F4FD);
    final borderColor =
        hasError ? const Color(0xFFE0A800) : const Color(0xFF86B7FE);
    final iconColor =
        hasError ? const Color(0xFF856404) : const Color(0xFF0B5ED7);

    final message = hasError
        ? 'تنبيه المزامنة: $rawError'
        : 'الخادم أعاد قوائم فارغة (المتاجر: 0، الدراسات: 0، الفواتير: 0).';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                hasError ? Icons.warning_amber_rounded : Icons.info_outline,
                color: iconColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (hasError)
                TextButton(
                  onPressed: controller.isLoading ? null : controller.clearError,
                  child: const Text('إخفاء'),
                ),
              TextButton.icon(
                onPressed:
                    controller.isLoading ? null : controller.loadFromDatabase,
                icon: controller.isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: Text(
                  controller.isLoading
                      ? 'جاري الفحص...'
                      : 'إعادة فحص Bootstrap',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
