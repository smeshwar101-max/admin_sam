import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum AuditActionType {
  login,
  loginFailed,
  logout,
  createUser,
  updateUser,
  deleteUser,
  createStore,
  updateStore,
  deleteStore,
  createOrder,
  updateOrder,
  deleteOrder,
  exportReport,
  other,
}

class AuditLogService {
  final String baseUrl;
  final String? authToken;
  final List<Map<String, dynamic>> logs = [];

  AuditLogService({
    required this.baseUrl,
    this.authToken,
  });

  String mapActionType(AuditActionType actionType) {
    switch (actionType) {
      case AuditActionType.login:
        return 'auth.login';
      case AuditActionType.loginFailed:
        return 'auth.login_failed';
      case AuditActionType.logout:
        return 'auth.logout';
      case AuditActionType.createUser:
        return 'users.create';
      case AuditActionType.updateUser:
        return 'users.update';
      case AuditActionType.deleteUser:
        return 'users.delete';
      case AuditActionType.createStore:
        return 'stores.create';
      case AuditActionType.updateStore:
        return 'stores.update';
      case AuditActionType.deleteStore:
        return 'stores.delete';
      case AuditActionType.createOrder:
        return 'orders.create';
      case AuditActionType.updateOrder:
        return 'orders.update';
      case AuditActionType.deleteOrder:
        return 'orders.delete';
      case AuditActionType.exportReport:
        return 'reports.export';
      case AuditActionType.other:
        return 'system.other';
    }
  }

  Future<bool> recordAction({
    required AuditActionType actionType,
    required String actorId,
    String targetId = '',
    Map<String, dynamic>? details,
  }) async {
    final payload = <String, dynamic>{
      'action': mapActionType(actionType),
      'actor_id': actorId,
      'target_id': targetId,
      'details': details ?? const <String, dynamic>{},
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    };
    logs.insert(0, payload);

    final uri = Uri.parse('$baseUrl/api/audit-logs');
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      if (authToken != null && authToken!.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $authToken');
      }
      request.write(jsonEncode(payload));
      final response = await request.close();
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> record({
    required AuditActionType actionType,
    required String actorId,
    String targetId = '',
    Map<String, dynamic>? details,
  }) {
    return recordAction(
      actionType: actionType,
      actorId: actorId,
      targetId: targetId,
      details: details,
    );
  }

  Future<List<Map<String, dynamic>>> fetchLogs({int limit = 100}) async {
    final uri = Uri.parse('$baseUrl/api/audit-logs?limit=$limit');
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      if (authToken != null && authToken!.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $authToken');
      }
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return List<Map<String, dynamic>>.from(logs);
      }
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      List<Map<String, dynamic>> parsed = const [];
      if (decoded is List) {
        parsed = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } else if (decoded is Map && decoded['logs'] is List) {
        parsed = (decoded['logs'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      logs
        ..clear()
        ..addAll(parsed);
      return List<Map<String, dynamic>>.from(logs);
    } catch (_) {
      return List<Map<String, dynamic>>.from(logs);
    } finally {
      client.close(force: true);
    }
  }

  Future<List<Map<String, dynamic>>> syncFromServer({int limit = 100}) {
    return fetchLogs(limit: limit);
  }
}
