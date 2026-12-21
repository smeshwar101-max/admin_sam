import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
    try {
      final res = await http
          .get(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $cleanToken',
            },
          )
          .timeout(const Duration(seconds: 60));

      debugPrint('[BOOTSTRAP] statusCode: ${res.statusCode}');

      if (res.statusCode < 200 || res.statusCode >= 300) {
        final preview = res.body.length > 250 ? res.body.substring(0, 250) : res.body;
        debugPrint('[BOOTSTRAP] errorBody: $preview');
        return BootstrapResult(
          statusCode: res.statusCode,
          errorMessage: 'فشل الجلب (${res.statusCode}): $preview',
        );
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        const msg = 'شكل الاستجابة غير متوقع (ليس JSON Object).';
        debugPrint('[BOOTSTRAP] $msg');
        return BootstrapResult(statusCode: res.statusCode, errorMessage: msg);
      }

      final users = (decoded['users'] as List?) ?? const [];
      final stores = (decoded['stores'] as List?) ?? const [];
      final orders = (decoded['orders'] as List?) ?? const [];
      final studies = (decoded['studies'] as List?) ?? const [];

      debugPrint(
        '[BOOTSTRAP] counts -> stores: ${stores.length}, studies: ${studies.length}, orders: ${orders.length}, users: ${users.length}',
      );

      return BootstrapResult(
        statusCode: res.statusCode,
        users: users,
        stores: stores,
        orders: orders,
        studies: studies,
      );
    } catch (e) {
      final msg = 'خطأ شبكة أو مهلة أثناء bootstrap: $e';
      debugPrint('[BOOTSTRAP] $msg');
      return BootstrapResult(statusCode: -1, errorMessage: msg);
    }
  }
}
