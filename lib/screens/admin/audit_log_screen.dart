import 'package:flutter/material.dart';
import '../../models/audit_log_entry.dart';
import '../../services/audit_log_service.dart';

class AuditLogScreen extends StatefulWidget {
  final AuditLogService auditService;

  const AuditLogScreen({
    super.key,
    required this.auditService,
  });

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _appFilter = 'all'; // all | admin_sam | sam_calculator
  String _statusFilter = 'all'; // all | success | failed

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min:$s';
  }

  String _appLabel(String appName) {
    if (appName == 'sam_calculator') return 'حاسبة سام';
    return 'إدارة سام';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('سجل العمليات (Audit Log)'),
          actions: [
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'مسح السجل',
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('مسح سجل العمليات'),
                    content: const Text(
                      'هل تريد مسح جميع السجلات المحفوظة على هذا الجهاز؟',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء'),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('مسح'),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await widget.auditService.clearLogs();
                }
              },
            ),
          ],
        ),
        body: AnimatedBuilder(
          animation: widget.auditService,
          builder: (context, _) {
            final q = _query.trim().toLowerCase();
            final filtered = widget.auditService.entries.where((e) {
              final matchApp = _appFilter == 'all' || e.appName == _appFilter;
              final matchStatus = _statusFilter == 'all' ||
                  (_statusFilter == 'success' && e.success) ||
                  (_statusFilter == 'failed' && !e.success);
              final matchQuery = q.isEmpty ||
                  e.actorName.toLowerCase().contains(q) ||
                  e.actorRole.toLowerCase().contains(q) ||
                  e.summary.toLowerCase().contains(q) ||
                  e.actionLabel.toLowerCase().contains(q) ||
                  (e.targetId?.toLowerCase().contains(q) ?? false);
              return matchApp && matchStatus && matchQuery;
            }).toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'بحث باسم المستخدم، الدور، العملية، أو التفاصيل...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('كل التطبيقات'),
                        selected: _appFilter == 'all',
                        onSelected: (_) => setState(() => _appFilter = 'all'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('إدارة سام'),
                        selected: _appFilter == 'admin_sam',
                        onSelected: (_) =>
                            setState(() => _appFilter = 'admin_sam'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('حاسبة سام'),
                        selected: _appFilter == 'sam_calculator',
                        onSelected: (_) =>
                            setState(() => _appFilter = 'sam_calculator'),
                      ),
                      const SizedBox(width: 12),
                      ChoiceChip(
                        label: const Text('الكل'),
                        selected: _statusFilter == 'all',
                        onSelected: (_) => setState(() => _statusFilter = 'all'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('ناجح'),
                        selected: _statusFilter == 'success',
                        onSelected: (_) =>
                            setState(() => _statusFilter = 'success'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('فاشل'),
                        selected: _statusFilter == 'failed',
                        onSelected: (_) =>
                            setState(() => _statusFilter = 'failed'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('لا توجد سجلات مطابقة.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final AuditLogEntry e = filtered[index];
                            return Card(
                              child: ListTile(
                                leading: Icon(
                                  e.success
                                      ? Icons.check_circle_outline
                                      : Icons.error_outline,
                                  color: e.success ? Colors.green : Colors.red,
                                ),
                                title: Text(
                                  '${e.actionLabel} • ${_appLabel(e.appName)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  'المستخدم: ${e.actorName} (${e.actorRole})\n'
                                  'التفاصيل: ${e.summary}\n'
                                  'الوقت: ${_formatDate(e.timestamp)}'
                                  '${e.targetId != null ? ' • المرجع: ${e.targetId}' : ''}',
                                ),
                                isThreeLine: true,
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
