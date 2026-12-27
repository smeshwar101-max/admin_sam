import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/admin_user_model.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';
import '../services/secure_token_storage.dart';
import 'workspace_repository.dart';

class ApiWorkspaceRepository implements WorkspaceRepository {
  final String baseUrl;
  String? authToken;
  final Duration timeout;
  final SecureTokenStorage _tokenStorage;

  ApiWorkspaceRepository({
    required this.baseUrl,
    this.authToken,
    this.timeout = const Duration(seconds: 60),
    SecureTokenStorage? tokenStorage,
  }) : _tokenStorage = tokenStorage ?? SecureTokenStorage();

  Future<void> clearToken() async {
    authToken = null;
    await _tokenStorage.clearToken();
  }

  Uri _buildUri(String path) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$cleanBase$cleanPath');
  }

  Map<String, String> _headers() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (authToken != null && authToken!.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${authToken!.trim()}';
    }
    return headers;
  }

  String _friendlyHttpError(int statusCode, String rawBody) {
    if (statusCode == 401) {
      return 'انتهت صلاحية الجلسة أو رمز الدخول غير صالح (401).';
    }
    if (statusCode == 403) {
      return 'عذراً، لا تملك الصلاحية المطلوبة لتنفيذ هذا الإجراء على الخادم (403).';
    }
    if (statusCode == 404) {
      return 'العنصر أو المسار المطلوب غير موجود على الخادم (404).';
    }
    if (statusCode >= 500) {
      return 'حدث خطأ داخلي في خادم النظام ($statusCode). يرجى المحاولة لاحقاً.';
    }
    return 'فشل الاتصال بالخادم ($statusCode): $rawBody';
  }

  Future<dynamic> _request({
    required String method,
    required String path,
    Object? body,
  }) async {
    final client = HttpClient();
    client.connectionTimeout = timeout;

    try {
      final uri = _buildUri(path);
      late HttpClientRequest request;

      switch (method.toUpperCase()) {
        case 'GET':
          request = await client.getUrl(uri);
          break;
        case 'POST':
          request = await client.postUrl(uri);
          break;
        case 'PUT':
          request = await client.putUrl(uri);
          break;
        case 'DELETE':
          request = await client.deleteUrl(uri);
          break;
        default:
          throw UnsupportedError('نوع الطلب غير مدعوم: $method');
      }

      _headers().forEach((key, value) {
        request.headers.set(key, value);
      });

      if (body != null) {
        final encoded = utf8.encode(jsonEncode(body));
        request.contentLength = encoded.length;
        request.add(encoded);
      }

      final response = await request.close().timeout(timeout);
      final responseBody = await response.transform(utf8.decoder).join();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint('[API] $method $path -> ${response.statusCode}: $responseBody');
        if (response.statusCode == 401) {
          await clearToken();
        }
        throw HttpException(
          _friendlyHttpError(response.statusCode, responseBody),
          uri: uri,
        );
      }

      if (responseBody.trim().isEmpty) return null;
      return jsonDecode(responseBody);
    } on SocketException {
      throw const SocketException(
        'تعذر الوصول إلى الخادم. تحقق من اتصال الإنترنت أو عنوان الخادم.',
      );
    } finally {
      client.close(force: true);
    }
  }

  AdminUserModel _userFromJson(Map<String, dynamic> json) {
    final rawPerms = json['permissions'];
    final permissions = rawPerms is List
        ? rawPerms.map((e) => e.toString()).toList()
        : <String>[];
    return AdminUserModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['full_name'] ?? '').toString(),
      phoneOrEmail: (json['phoneOrEmail'] ??
              json['phone_or_email'] ??
              json['phone'] ??
              json['email'] ??
              '')
          .toString(),
      role: (json['role'] ?? 'user').toString(),
      isActive: (json['isActive'] ?? json['is_active'] ?? true) == true,
      permissions: permissions,
      storeId: (json['storeId'] ?? json['store_id'])?.toString(),
    );
  }

  Map<String, dynamic> _userToJson(AdminUserModel user) => {
        'id': user.id,
        'name': user.name,
        'phone_or_email': user.phoneOrEmail,
        'role': user.role,
        'is_active': user.isActive,
        'permissions': user.permissions,
        'store_id': user.storeId,
      };

  Future<AdminUserModel> loginWithCredentials({
    required String phoneOrEmail,
    required String password,
  }) async {
    final data = await _request(
      method: 'POST',
      path: '/api/auth/login',
      body: {
        'phone_or_email': phoneOrEmail.trim(),
        'password': password,
      },
    );
    if (data is! Map<String, dynamic>) {
      throw const FormatException('استجابة تسجيل الدخول غير صالحة.');
    }
    final token = (data['token'] ?? data['accessToken'] ?? '').toString().trim();
    if (token.isNotEmpty) {
      authToken = token;
      await _tokenStorage.writeToken(token);
      debugPrint('[AUTH] Token received (length=${token.length})');
    } else {
      debugPrint('[AUTH] WARNING: No token in login response');
    }
    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return _userFromJson(rawUser);
    }
    throw const FormatException('بيانات المستخدم مفقودة في استجابة تسجيل الدخول.');
  }

  Future<void> createUserAccount({
    required AdminUserModel user,
    required String password,
  }) async {
    final payload = _userToJson(user)..['password'] = password;
    await _request(
      method: 'POST',
      path: '/api/admin/users/upsert',
      body: payload,
    );
  }

  Future<void> createUser({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String role,
    String? storeId,
    List<String> permissions = const [],
  }) async {
    final contact = email.trim().isNotEmpty ? email.trim() : phone.trim();
    final user = AdminUserModel(
      id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      phoneOrEmail: contact,
      role: role,
      isActive: true,
      permissions: permissions,
      storeId: storeId,
    );
    await createUserAccount(user: user, password: password);
  }

  List<T> _safeParseList<T>(
    dynamic raw,
    T Function(Map<String, dynamic>) parser,
    String label,
  ) {
    if (raw is! List) return <T>[];
    final items = <T>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        items.add(parser(Map<String, dynamic>.from(item)));
      } catch (e) {
        debugPrint('[BOOTSTRAP] Failed to parse $label item: $e');
      }
    }
    return items;
  }

  @override
  Future<WorkspaceSnapshot> loadAll() async {
    final data = await _request(method: 'GET', path: '/api/workspace/bootstrap');
    if (data is! Map<String, dynamic>) {
      debugPrint('[BOOTSTRAP] Unexpected payload type: ${data.runtimeType}');
      return const WorkspaceSnapshot();
    }

    final users = _safeParseList(data['users'], _userFromJson, 'users');
    final rawParsedStores =
        _safeParseList(data['stores'], StoreModel.fromJson, 'stores');
    final stores = rawParsedStores.where((s) {
      final valid = s.id.trim().isNotEmpty;
      if (!valid) {
        debugPrint('[BOOTSTRAP] Dropped store with empty id: name="${s.name}"');
      }
      return valid;
    }).toList();
    final orders = _safeParseList(data['orders'], OrderModel.fromJson, 'orders');
    final studies =
        _safeParseList(data['studies'], ProjectStudyModel.fromJson, 'studies');

    debugPrint(
      '[BOOTSTRAP] users=${users.length}, stores=${stores.length}/${rawParsedStores.length}, orders=${orders.length}, studies=${studies.length}',
    );

    return WorkspaceSnapshot(
      users: users,
      stores: stores,
      orders: orders,
      studies: studies,
    );
  }

  @override
  Future<void> saveUser(AdminUserModel user) async {
    await _request(
      method: 'POST',
      path: '/api/admin/users/upsert',
      body: _userToJson(user),
    );
  }

  @override
  Future<void> saveStore(StoreModel store) async {
    await _request(
      method: 'POST',
      path: '/api/stores',
      body: store.toJson(),
    );
  }

  @override
  Future<void> saveOrder(OrderModel order) async {
    await _request(
      method: 'POST',
      path: '/api/orders',
      body: order.toJson(),
    );
  }

  @override
  Future<void> saveStudy(ProjectStudyModel study) async {
    await _request(
      method: 'POST',
      path: '/api/studies',
      body: study.toJson(),
    );
  }

  @override
  Future<void> deleteStudy(String studyId) async {
    await _request(
      method: 'DELETE',
      path: '/api/studies/$studyId',
    );
  }

  @override
  Future<void> syncAll(WorkspaceSnapshot snapshot) async {
    final validStores =
        snapshot.stores.where((s) => s.id.trim().isNotEmpty).toList();
    await _request(
      method: 'POST',
      path: '/api/workspace/sync',
      body: {
        'users': snapshot.users.map(_userToJson).toList(),
        'stores': validStores.map((s) => s.toJson()).toList(),
        'orders': snapshot.orders.map((o) => o.toJson()).toList(),
        'studies': snapshot.studies.map((st) => st.toJson()).toList(),
      },
    );
  }

  @override
  Future<void> syncStores(List<StoreModel> stores) async {
    final validStores = stores.where((s) => s.id.trim().isNotEmpty).toList();
    await _request(
      method: 'POST',
      path: '/api/workspace/sync',
      body: {
        'stores': validStores.map((s) => s.toJson()).toList(),
      },
    );
  }
}
