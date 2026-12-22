// المسار: admin_sam/lib/services/secure_token_storage.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureTokenStorage {
  static const String _tokenKey = 'sam_energy_auth_token_v1';
  static const String _userSessionKey = 'sam_energy_auth_user_v1';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  Future<String?> readToken() async {
    try {
      final value = await _storage.read(key: _tokenKey);
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (e) {
      debugPrint('[SECURE_STORAGE] readToken failed: $e');
      return null;
    }
  }

  Future<void> writeToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await clearToken();
      return;
    }
    try {
      await _storage.write(key: _tokenKey, value: trimmed);
    } catch (e) {
      debugPrint('[SECURE_STORAGE] writeToken failed: $e');
    }
  }

  Future<void> clearToken() async {
    try {
      await _storage.delete(key: _tokenKey);
    } catch (e) {
      debugPrint('[SECURE_STORAGE] clearToken failed: $e');
    }
  }

  Future<String?> readUserJson() async {
    try {
      final value = await _storage.read(key: _userSessionKey);
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (e) {
      debugPrint('[SECURE_STORAGE] readUserJson failed: $e');
      return null;
    }
  }

  Future<void> writeUserJson(String jsonString) async {
    final trimmed = jsonString.trim();
    if (trimmed.isEmpty) {
      await clearSession();
      return;
    }
    try {
      await _storage.write(key: _userSessionKey, value: trimmed);
    } catch (e) {
      debugPrint('[SECURE_STORAGE] writeUserJson failed: $e');
    }
  }

  Future<void> clearSession() async {
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _userSessionKey);
    } catch (e) {
      debugPrint('[SECURE_STORAGE] clearSession failed: $e');
    }
  }
}
