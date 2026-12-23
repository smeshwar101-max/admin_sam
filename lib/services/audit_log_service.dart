import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../models/audit_log_entry.dart';

class AuditLogService extends ChangeNotifier {
  static const String _storageKey = 'sam_energy_audit_logs_v1';
  static const int _maxEntries = 500;
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  final List<AuditLogEntry> _logs = [];

  List<AuditLogEntry> get logs => List.unmodifiable(_logs);

  Future<void> loadLogs() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final loaded = <AuditLogEntry>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final createdAt =
            DateTime.tryParse((item['createdAt'] ?? item['created_at'] ?? '').toString()) ??
                DateTime.now();
        loaded.add(
          AuditLogEntry(
            id: (item['id'] ?? 'local_${createdAt.microsecondsSinceEpoch}').toString(),
            appName: (item['appName'] ?? item['app_name'] ?? 'admin_sam').toString(),
            actorId: (item['actorId'] ?? item['actor_id'] ?? 'unknown').toString(),
            actorName: (item['actorName'] ?? item['actor_name'] ?? 'مستخدم').toString(),
            actorRole: (item['actorRole'] ?? item['actor_role'] ?? 'unknown').toString(),
            actionType: _mapActionType((item['actionType'] ?? item['action_type'] ?? '').toString()),
            summary: (item['summary'] ?? '').toString(),
            targetId: (item['targetId'] ?? item['target_id'])?.toString(),
            success: item['success'] != false,
            createdAt: createdAt,
          ),
        );
      }

      loaded.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _logs
        ..clear()
        ..addAll(loaded.take(_maxEntries));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistLogs() async {
    try {
      final data = _logs
          .take(_maxEntries)
          .map(
            (e) => {
              'id': e.id,
              'appName': e.appName,
              'actorId': e.actorId,
              'actorName': e.actorName,
              'actorRole': e.actorRole,
              'actionType': e.actionType.name,
              'summary': e.summary,
              'targetId': e.targetId,
              'success': e.success,
              'createdAt': e.createdAt.toIso8601String(),
            },
          )
          .toList();
      await _storage.write(key: _storageKey, value: jsonEncode(data));
    } catch (_) {}
  }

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
    if (_logs.length > _maxEntries) {
      _logs.removeRange(_maxEntries, _logs.length);
    }
    await _persistLogs();
    notifyListeners();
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
      final resp = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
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
        final createdStr = (item['created_at'] ?? item['timestamp'] ?? '').toString();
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
        ..addAll(merged.take(_maxEntries));
      await _persistLogs();
      notifyListeners();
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
