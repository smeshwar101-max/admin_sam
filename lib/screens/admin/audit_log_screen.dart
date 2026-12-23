import 'package:flutter/material.dart';
import '../../services/audit_log_service.dart';

class AuditLogScreen extends StatefulWidget {
  final AuditLogService service;

  const AuditLogScreen({super.key, required this.service});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  bool _loading = false;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _items = List<Map<String, dynamic>>.from(widget.service.logs);
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final rows = await widget.service.syncFromServer();
    if (!mounted) return;
    setState(() {
      _items = rows;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('سجل العمليات والتدقيق'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : _refresh,
            ),
          ],
        ),
        body: _loading && _items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
                ? const Center(child: Text('لا توجد سجلات بعد.'))
                : ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final entry = _items[index];
                      final action = (entry['action'] ?? '').toString();
                      final actor = (entry['actor_id'] ?? '').toString();
                      final target = (entry['target_id'] ?? '').toString();
                      final timestamp = (entry['timestamp'] ?? '').toString();
                      return ListTile(
                        leading: const Icon(Icons.receipt_long),
                        title: Text(action.isEmpty ? 'عملية' : action),
                        subtitle: Text(
                          'المنفّذ: $actor${target.isNotEmpty ? ' • الهدف: $target' : ''}',
                        ),
                        trailing: Text(
                          timestamp.length >= 16 ? timestamp.substring(0, 16) : timestamp,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
