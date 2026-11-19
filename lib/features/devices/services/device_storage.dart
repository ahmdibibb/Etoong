import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Token perangkat di penyimpanan aman.
///
/// Hanya token perangkat yang disimpan. Sesi Auth tetap milik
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

  Future<String?> readToken() async {
    try {
      final token = await _storage.read(key: _tokenKey);
      return token == null || token.isEmpty ? null : token;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  Future<void> clearToken() => _storage.delete(key: _tokenKey);
}
