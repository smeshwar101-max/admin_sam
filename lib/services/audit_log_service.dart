import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/audit_log_entry.dart';

class AuditLogService extends ChangeNotifier {
  static const String _storageKey = 'sam_energy_audit_logs_v1';
  static const int _maxEntries = 500;
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  final List<AuditLogEntry> _logs = [];

  List<AuditLogEntry> get logs => List.unmodifiable(_logs);

  DateTime _entryTimestamp(AuditLogEntry e) {
    final dynamic d = e;
    try {
      final ts = d.timestamp;
      if (ts is DateTime) return ts;
      if (ts is String) {
        final parsed = DateTime.tryParse(ts);
        if (parsed != null) return parsed;
      }
    } catch (_) {}
    try {
      final ca = d.createdAt;
      if (ca is DateTime) return ca;
      if (ca is String) {
        final parsed = DateTime.tryParse(ca);
        if (parsed != null) return parsed;
      }
    } catch (_) {}
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  AuditLogEntry _buildEntry({
    required String id,
    required String appName,
    required String actorId,
    required String actorName,
    required String actorRole,
    required AuditActionType actionType,
    required String summary,
    String? targetId,
    bool success = true,
    required DateTime timestamp,
  }) {
    final dynamic ctor = AuditLogEntry;
    try {
      return AuditLogEntry(
        id: id,
        timestamp: timestamp,
        appName: appName,
        actorId: actorId,
        actorName: actorName,
        actorRole: actorRole,
        actionType: actionType,
        summary: summary,
        targetId: targetId,
        success: success,
      );
    } catch (_) {
      return ctor(
        id: id,
        createdAt: timestamp,
        appName: appName,
        actorId: actorId,
        actorName: actorName,
        actorRole: actorRole,
        actionType: actionType,
        summary: summary,
        targetId: targetId,
        success: success,
      );
    }
  }

  Future<void> loadLogs() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final loaded = <AuditLogEntry>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final tsStr = (item['timestamp'] ??
                item['createdAt'] ??
                item['created_at'] ??
                '')
            .toString();
        final ts = DateTime.tryParse(tsStr) ?? DateTime.now();
        loaded.add(
          _buildEntry(
            id: (item['id'] ?? 'local_${ts.microsecondsSinceEpoch}').toString(),
            appName:
                (item['appName'] ?? item['app_name'] ?? 'admin_sam').toString(),
            actorId:
                (item['actorId'] ?? item['actor_id'] ?? 'unknown').toString(),
            actorName:
                (item['actorName'] ?? item['actor_name'] ?? 'مستخدم').toString(),
            actorRole:
                (item['actorRole'] ?? item['actor_role'] ?? 'unknown').toString(),
            actionType: _mapActionType(
              (item['actionType'] ?? item['action_type'] ?? '').toString(),
            ),
            summary: (item['summary'] ?? '').toString(),
            targetId: (item['targetId'] ?? item['target_id'])?.toString(),
            success: item['success'] != false,
            timestamp: ts,
          ),
        );
      }

      loaded.sort((a, b) => _entryTimestamp(b).compareTo(_entryTimestamp(a)));
      _logs
        ..clear()
        ..addAll(loaded.take(_maxEntries));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistLogs() async {
    try {
      final data = _logs.take(_maxEntries).map((e) {
        final dynamic d = e;
        String? targetId;
        try {
          targetId = d.targetId?.toString();
        } catch (_) {}
        return {
          'id': d.id,
          'appName': d.appName,
          'actorId': d.actorId,
          'actorName': d.actorName,
          'actorRole': d.actorRole,
          'actionType': d.actionType.name,
          'summary': d.summary,
          'targetId': targetId,
          'success': d.success,
          'timestamp': _entryTimestamp(e).toIso8601String(),
        };
      }).toList();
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
    final now = DateTime.now();
    final entry = _buildEntry(
      id: 'local_${now.microsecondsSinceEpoch}',
      appName: appName,
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
      actionType: actionType,
      summary: summary,
      targetId: targetId,
      success: success,
      timestamp: now,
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

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(uri);
      req.headers.set('Accept', 'application/json');
      if (bearerToken != null && bearerToken.trim().isNotEmpty) {
        req.headers.set('Authorization', 'Bearer ${bearerToken.trim()}');
      }

      final resp = await req.close().timeout(const Duration(seconds: 20));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return 'فشل جلب السجل المركزي (${resp.statusCode}).';
      }

      final decoded = jsonDecode(body);
      final rawList = decoded is Map && decoded['logs'] is List
          ? decoded['logs'] as List
          : (decoded is List ? decoded : const []);

      final mergedByKey = <String, AuditLogEntry>{};
      for (final e in _logs) {
        final dynamic d = e;
        mergedByKey[d.id.toString()] = e;
      }

      for (final item in rawList) {
        if (item is! Map) continue;
        final id = (item['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final remoteApp = (item['app_name'] ?? 'admin_sam').toString();
        final actionRaw = (item['action_type'] ?? '').toString();
        final createdStr =
            (item['timestamp'] ?? item['created_at'] ?? '').toString();
        final createdAt = DateTime.tryParse(createdStr) ?? DateTime.now();

        mergedByKey['srv_$id'] = _buildEntry(
          id: 'srv_$id',
          appName: remoteApp,
          actorId: (item['actor_id'] ?? '').toString(),
          actorName: (item['actor_name'] ?? '').toString(),
          actorRole: (item['actor_role'] ?? '').toString(),
          actionType: _mapActionType(actionRaw),
          summary: (item['summary'] ?? '').toString(),
          targetId: item['target_id']?.toString(),
          success: item['success'] != false,
          timestamp: createdAt,
        );
      }

      final merged = mergedByKey.values.toList()
        ..sort((a, b) => _entryTimestamp(b).compareTo(_entryTimestamp(a)));

      _logs
        ..clear()
        ..addAll(merged.take(_maxEntries));
      await _persistLogs();
      notifyListeners();
      return null;
    } catch (e) {
      return 'تعذر مزامنة السجل المركزي: $e';
    } finally {
      client.close(force: true);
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
