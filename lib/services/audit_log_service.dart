import 'dart:convert';
import 'dart:io';

enum AuditActionType {
  login,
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

  AuditLogService({
    required this.baseUrl,
    this.authToken,
  });

  String mapActionType(AuditActionType actionType) {
    switch (actionType) {
      case AuditActionType.login:
        return 'auth.login';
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
    final uri = Uri.parse('$baseUrl/api/audit-logs');
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      if (authToken != null && authToken!.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $authToken');
      }
      request.write(jsonEncode({
        'action': mapActionType(actionType),
        'actor_id': actorId,
        'target_id': targetId,
        'details': details ?? const <String, dynamic>{},
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      }));
      final response = await request.close();
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<List>> fetchLogs({int limit = 100}) async {
    final uri = Uri.parse('$baseUrl/api/audit-logs?limit=$limit');
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      if (authToken != null && authToken!.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $authToken');
      }
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is List) {
        return decoded
            .whereType()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      if (decoded is Map && decoded['logs'] is List) {
        return (decoded['logs'] as List)
            .whereType()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    } finally {
      client.close(force: true);
    }
  }
}
