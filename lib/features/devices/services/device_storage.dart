import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../utils/app_logger.dart';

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
  static const _lastEmployee = 'device_last_employee';
  static const _lastEmployeeLabel = 'device_last_employee_label';
  static const _branchLabel = 'device_branch_label';

  final FlutterSecureStorage _storage;
  bool _ignoreRevokedToken = false;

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

  Future<({String? token, String? id})> _read({
    bool requireReadable = false,
  }) async {
    if (_ignoreRevokedToken) return (token: null, id: null);
    try {
      final value = await _storage.read(key: _tokenKey);
      if (_ignoreRevokedToken || value == null || value.isEmpty) {
        return (token: null, id: null);
      }
      if (!value.startsWith('{')) return (token: value, id: null);
      final data = jsonDecode(value) as Map<String, dynamic>;
      return (token: data['token'] as String, id: data['id'] as String);
    } catch (error) {
      if (requireReadable) rethrow;
      AppLogger.warning(
        'deviceToken.read failed (${error.runtimeType})',
        tag: 'Startup',
      );
      return (token: null, id: null);
    }
  }

  Future<String?> readToken() async =>
      (await _read(requireReadable: true)).token;

  Future<String?> readDeviceId() async => (await _read()).id;

  Future<void> saveToken(String token, {String? deviceId}) async {
    await _storage.write(
      key: _tokenKey,
      value: deviceId == null
          ? token
          : jsonEncode({'token': token, 'id': deviceId}),
    );
    _ignoreRevokedToken = false;
  }

  Future<String?> readLastEmployee() async =>
      (await SharedPreferences.getInstance()).getString(_lastEmployee);

  Future<({String id, String name})?> readLastEmployeeLabel() async {
    final label = (await SharedPreferences.getInstance()).getStringList(
      _lastEmployeeLabel,
    );
    return switch (label) {
      [final id, final name] => (id: id, name: name),
      _ => null,
    };
  }

  Future<void> saveLastEmployee(String? id, {String? name}) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_lastEmployee);
    } else {
      await prefs.setString(_lastEmployee, id);
    }
    if (id == null || name == null || name.isEmpty) {
      await prefs.remove(_lastEmployeeLabel);
    } else {
      await prefs.setStringList(_lastEmployeeLabel, [id, name]);
    }
  }

  Future<List<String>?> readBranchLabel() async =>
      (await SharedPreferences.getInstance()).getStringList(_branchLabel);

  Future<void> saveBranchLabel(
    String id,
    String business,
    String branch,
  ) async {
    await (await SharedPreferences.getInstance()).setStringList(_branchLabel, [
      id,
      business,
      branch,
    ]);
  }

  Future<void> clearToken() async {
    await _storage.delete(key: _tokenKey);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastEmployee);
      await prefs.remove(_lastEmployeeLabel);
      await prefs.remove(_branchLabel);
    } catch (_) {
      // Pemutusan sesi tidak bergantung pada preferensi tampilan.
    }
  }

  Future<void> clearRevokedToken() async {
    _ignoreRevokedToken = true;
    try {
      await clearToken();
    } catch (_) {
      // Token yang dicabut tetap tidak boleh dipakai saat penyimpanan gagal.
    }
  }
}
