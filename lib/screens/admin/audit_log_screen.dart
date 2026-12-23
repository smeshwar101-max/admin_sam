import 'package:flutter/material.dart';
import '../../main.dart' show kApiBaseUrl;
import '../../services/audit_log_service.dart';
import '../../services/secure_token_storage.dart';

class AuditLogScreen extends StatefulWidget {
  final AuditLogService auditService;

  const AuditLogScreen({super.key, required this.auditService});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  String _appFilter = 'all';
  bool _isSyncing = false;
  String? _syncError;

  @override
  void initState() {
    super.initState();
    _syncLogs();
  }

  Future<void> _syncLogs() async {
    if (_isSyncing) return;
    setState(() {
      _isSyncing = true;
      _syncError = null;
    });

    final token = await SecureTokenStorage().readToken();
    final err = await widget.auditService.syncFromServer(
      baseUrl: kApiBaseUrl,
      bearerToken: token,
      appName: _appFilter,
    );

    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _syncError = err;
    });
  }

  String _appLabel(String appName) {
    switch (appName) {
      case 'sam_calculator':
        return 'تطبيق سام (الحاسبة)';
      case 'admin_sam':
        return 'تطبيق الإدارة';
      default:
        return appName;
    }
  }

  String _formatTimestamp(dynamic item) {
    try {
      final ts = item.timestamp;
      if (ts is DateTime) return ts.toIso8601String();
      if (ts != null) return ts.toString();
    } catch (_) {}
    try {
      final ca = item.createdAt;
      if (ca is DateTime) return ca.toIso8601String();
      if (ca != null) return ca.toString();
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final allLogs = widget.auditService.logs;
    final adminCount = allLogs.where((e) => e.appName == 'admin_sam').length;
    final calcCount =
        allLogs.where((e) => e.appName == 'sam_calculator').length;

    final filtered = _appFilter == 'all'
        ? allLogs
        : allLogs.where((e) => e.appName == _appFilter).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('سجل العمليات الموحد'),
          actions: [
            IconButton(
              tooltip: 'مزامنة من الخادم',
              onPressed: _isSyncing ? null : _syncLogs,
              icon: _isSyncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('الكل (${allLogs.length})'),
                      selected: _appFilter == 'all',
                      onSelected: (_) {
                        setState(() => _appFilter = 'all');
                        _syncLogs();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('الإدارة ($adminCount)'),
                      selected: _appFilter == 'admin_sam',
                      onSelected: (_) {
                        setState(() => _appFilter = 'admin_sam');
                        _syncLogs();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('تطبيق سام ($calcCount)'),
                      selected: _appFilter == 'sam_calculator',
                      onSelected: (_) {
                        setState(() => _appFilter = 'sam_calculator');
                        _syncLogs();
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (_syncError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Card(
                  color: Colors.amber.shade50,
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.info_outline),
                    title: Text(_syncError!),
                  ),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _syncLogs,
                child: filtered.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 140),
                          Center(child: Text('لا توجد سجلات مطابقة.')),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final item = filtered[i];
                          final timeText = _formatTimestamp(item);
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                item.success
                                    ? Icons.check_circle_outline
                                    : Icons.error_outline,
                                color: item.success ? Colors.green : Colors.red,
                              ),
                              title: Text(item.summary),
                              subtitle: Text(
                                'المصدر: ${_appLabel(item.appName)} • المستخدم: ${item.actorName} (${item.actorRole})'
                                '${timeText.isNotEmpty ? '\nالوقت: $timeText' : ''}',
                              ),
                              isThreeLine: true,
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
