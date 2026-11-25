import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Token perangkat di penyimpanan aman.
///
/// Token dan ID perangkat disimpan bersama. Sesi Auth tetap milik
/// `supabase_flutter`; PIN dan kata sandi tidak pernah ditulis.
class DeviceStorage {
  DeviceStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              // Tidak ikut backup dan tidak pindah perangkat.
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const _tokenKey = 'device_token';
  static const _installedKey = 'device_storage_installed';

  final FlutterSecureStorage _storage;

  /// iOS dapat mempertahankan Keychain setelah aplikasi dihapus. Penanda di
  /// `shared_preferences` memastikan token lama dibuang pada pemasangan baru.
  Future<void> ensureInstalled() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_installedKey) ?? false) return;
    await clearToken();
    if (!await prefs.setBool(_installedKey, true)) {
      throw StateError('Penanda pemasangan tidak dapat disimpan.');
    }
  }

  Future<({String? token, String? id})> _read() async {
    try {
      final value = await _storage.read(key: _tokenKey);
      if (value == null || value.isEmpty) return (token: null, id: null);
      if (!value.startsWith('{')) return (token: value, id: null);
      final data = jsonDecode(value) as Map<String, dynamic>;
      return (token: data['token'] as String, id: data['id'] as String);
    } catch (_) {
      return (token: null, id: null);
    }
  }

  Future<String?> readToken() async => (await _read()).token;

  Future<String?> readDeviceId() async => (await _read()).id;

  Future<void> saveToken(String token, {String? deviceId}) => _storage.write(
    key: _tokenKey,
    value: deviceId == null
        ? token
        : jsonEncode({'token': token, 'id': deviceId}),
  );

  Future<void> clearToken() => _storage.delete(key: _tokenKey);
}
