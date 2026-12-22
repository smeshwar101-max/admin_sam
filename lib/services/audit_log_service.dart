import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/audit_log_entry.dart';

class AuditLogService extends ChangeNotifier {
  static const String _storageKey = 'sam_energy_audit_logs_v1';
  static const int _maxEntries = 500;

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  final List<AuditLogEntry> _entries = [];
  bool _loaded = false;

  List<AuditLogEntry> get entries => List.unmodifiable(_entries);
  bool get isLoaded => _loaded;

  Future<void> loadLogs() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.trim().isEmpty) {
        _loaded = true;
        notifyListeners();
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final parsed = <AuditLogEntry>[];
        for (final item in decoded) {
          if (item is Map) {
            try {
              parsed.add(
                AuditLogEntry.fromJson(Map<String, dynamic>.from(item)),
              );
            } catch (_) {}
          }
        }
        _entries
          ..clear()
          ..addAll(parsed.take(_maxEntries));
      }
    } catch (e) {
      debugPrint('[AUDIT_LOG] loadLogs failed: $e');
    } finally {
      _loaded = true;
      notifyListeners();
    }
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
      id: 'log_${DateTime.now().microsecondsSinceEpoch}',
      timestamp: DateTime.now(),
      appName: appName.trim().isEmpty ? 'admin_sam' : appName.trim(),
      actorId: actorId.trim().isEmpty ? 'anonymous' : actorId.trim(),
      actorName: actorName.trim().isEmpty ? 'مستخدم غير معروف' : actorName.trim(),
      actorRole: actorRole.trim().isEmpty ? 'unknown' : actorRole.trim(),
      actionType: actionType,
      summary: summary.trim(),
      targetId: targetId,
      success: success,
    );

    _entries.insert(0, entry);
    if (_entries.length > _maxEntries) {
      _entries.removeRange(_maxEntries, _entries.length);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> clearLogs() async {
    _entries.clear();
    notifyListeners();
    try {
      await _storage.delete(key: _storageKey);
    } catch (e) {
      debugPrint('[AUDIT_LOG] clearLogs failed: $e');
    }
  }

  Future<void> _persist() async {
    try {
      final payload = jsonEncode(_entries.map((e) => e.toJson()).toList());
      await _storage.write(key: _storageKey, value: payload);
    } catch (e) {
      debugPrint('[AUDIT_LOG] _persist failed: $e');
    }
  }
}
