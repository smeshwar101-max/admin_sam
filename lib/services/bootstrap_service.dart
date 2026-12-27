import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class BootstrapResult {
  final int statusCode;
  final List<dynamic> users;
  final List<dynamic> stores;
  final List<dynamic> orders;
  final List<dynamic> studies;
  final String? errorMessage;

  const BootstrapResult({
    required this.statusCode,
    this.users = const [],
    this.stores = const [],
    this.orders = const [],
    this.studies = const [],
    this.errorMessage,
  });

  bool get isOk => statusCode >= 200 && statusCode < 300 && errorMessage == null;
}

class BootstrapService {
  static const String baseUrl = 'https://admin-sam.onrender.com';

  static Future<BootstrapResult> fetchBootstrap(String token) async {
    final cleanToken = token.trim();
    if (cleanToken.isEmpty) {
      const msg = 'التوكن فارغ (لم يتم تمرير Bearer token بعد تسجيل الدخول).';
      debugPrint('[BOOTSTRAP] $msg');
      return const BootstrapResult(statusCode: 401, errorMessage: msg);
    }

    final uri = Uri.parse('$baseUrl/api/workspace/bootstrap');
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 60);

    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 60));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $cleanToken');

      final response = await request.close().timeout(const Duration(seconds: 60));
      final body = await response.transform(utf8.decoder).join();
      final statusCode = response.statusCode;

      debugPrint('[BOOTSTRAP] statusCode: $statusCode');

      if (statusCode < 200 || statusCode >= 300) {
        final preview = body.length > 250 ? body.substring(0, 250) : body;
        debugPrint('[BOOTSTRAP] errorBody: $preview');
        return BootstrapResult(
          statusCode: statusCode,
          errorMessage: 'فشل الجلب ($statusCode): $preview',
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        const msg = 'شكل الاستجابة غير متوقع (ليس JSON Object).';
        debugPrint('[BOOTSTRAP] $msg');
        return BootstrapResult(statusCode: statusCode, errorMessage: msg);
      }

      final users = (decoded['users'] as List?) ?? const [];
      final stores = (decoded['stores'] as List?) ?? const [];
      final orders = (decoded['orders'] as List?) ?? const [];
      final studies = (decoded['studies'] as List?) ?? const [];

      debugPrint(
        '[BOOTSTRAP] counts -> stores: ${stores.length}, studies: ${studies.length}, orders: ${orders.length}, users: ${users.length}',
      );

      return BootstrapResult(
        statusCode: statusCode,
        users: users,
        stores: stores,
        orders: orders,
        studies: studies,
      );
    } catch (e) {
      final msg = 'خطأ شبكة أو مهلة أثناء bootstrap: $e';
      debugPrint('[BOOTSTRAP] $msg');
      return BootstrapResult(statusCode: -1, errorMessage: msg);
    } finally {
      client.close(force: true);
    }
  }
}

