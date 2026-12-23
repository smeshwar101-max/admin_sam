import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/audit_log_entry.dart';

class AuditLogService {
  final List<AuditLogEntry> _logs = [];

  List<AuditLogEntry> get logs => List.unmodifiable(_logs);

  Future<void> loadLogs() async {}

  Future<void> record({
    required String appName,
    required String actorId,
    required String actorName,
    required String actorRole,
    required AuditActionType actionType,
    required String summary,
    String? targetId,
    bool success = true,
  }) async {
    final entry = AuditLogEntry(
      id: 'local_${DateTime.now().microsecondsSinceEpoch}',
      appName: appName,
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
      actionType: actionType,
      summary: summary,
      targetId: targetId,
      success: success,
      createdAt: DateTime.now(),
    );
    _logs.insert(0, entry);
  }

  Future<String?> syncFromServer({
    required String baseUrl,
    String? bearerToken,
    String? appName,
    int limit = 150,
  }) async {
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanBase.isEmpty) return 'رابط الخادم غير مضبوط.';

    final query = <String, String>{'limit': '$limit'};
    if (appName != null && appName.isNotEmpty && appName != 'all') {
      query['app_name'] = appName;
    }

    final uri =
        Uri.parse('$cleanBase/api/audit-logs').replace(queryParameters: query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (bearerToken != null && bearerToken.trim().isNotEmpty)
        'Authorization': 'Bearer ${bearerToken.trim()}',
    };

    try {
      final resp =
          await http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return 'فشل جلب السجل المركزي (${resp.statusCode}).';
      }

      final decoded = jsonDecode(resp.body);
      final rawList = decoded is Map && decoded['logs'] is List
          ? decoded['logs'] as List
          : (decoded is List ? decoded : const []);

      final mergedByKey = <String, AuditLogEntry>{};
      for (final e in _logs) {
        mergedByKey[e.id] = e;
      }

      for (final item in rawList) {
        if (item is! Map) continue;
        final id = (item['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final remoteApp = (item['app_name'] ?? 'admin_sam').toString();
        final actionRaw = (item['action_type'] ?? '').toString();
        final createdStr = (item['created_at'] ?? '').toString();
        final createdAt = DateTime.tryParse(createdStr) ?? DateTime.now();

        mergedByKey['srv_$id'] = AuditLogEntry(
          id: 'srv_$id',
          appName: remoteApp,
          actorId: (item['actor_id'] ?? '').toString(),
          actorName: (item['actor_name'] ?? '').toString(),
          actorRole: (item['actor_role'] ?? '').toString(),
          actionType: _mapActionType(actionRaw),
          summary: (item['summary'] ?? '').toString(),
          targetId: item['target_id']?.toString(),
          success: item['success'] != false,
          createdAt: createdAt,
        );
      }

      final merged = mergedByKey.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _logs
        ..clear()
        ..addAll(merged);
      return null;
    } catch (e) {
      return 'تعذر مزامنة السجل المركزي: $e';
    }
  }

  AuditActionType _mapActionType(String raw) {
    switch (raw) {
      case 'loginSuccess':
      case 'login_success':
        return AuditActionType.loginSuccess;
      case 'sessionRestored':
      case 'session_restored':
        return AuditActionType.sessionRestored;
      case 'bootstrapLoaded':
      case 'bootstrap_loaded':
        return AuditActionType.bootstrapLoaded;
      case 'bootstrapFailed':
      case 'bootstrap_failed':
        return AuditActionType.bootstrapFailed;
      case 'logout':
        return AuditActionType.logout;
      default:
        return AuditActionType.bootstrapLoaded;
    }
  }
}
