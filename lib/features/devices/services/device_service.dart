import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../models/device_models.dart';
import 'device_storage.dart';

/// Pemanggilan perangkat: dua Edge Function publik dan RPC terautentikasi.
class DeviceService {
  DeviceService({SupabaseClient? client, DeviceStorage? storage})
    : _client = client ?? SupabaseConfig.client,
      _storage = storage ?? DeviceStorage();

  final SupabaseClient _client;
  final DeviceStorage _storage;

  Future<List<DeviceEmployee>> fetchEmployees(String token) async {
    final data = await _invoke('device-employees', {'device_token': token});
    final rows = data is Map ? data['employees'] : data;
    return (rows as List? ?? const [])
        .map((row) => DeviceEmployee.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Menukar nama + PIN menjadi `token_hash` GoTrue. Fungsi tidak membuat sesi.
  Future<DeviceLoginResult> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async {
    final data = await _invoke('device-login', {
      'device_token': token,
      'employee_id': employeeId,
      'pin': pin,
    });
    final map = Map<String, dynamic>.from(data as Map);
    return DeviceLoginResult(
      tokenHash: map['token_hash'] as String,
      storeId: map['store_id'] as String,
      mustChangePin: map['must_change_pin'] == true,
    );
  }

  /// `verifyOtp` dijalankan di perangkat ini supaya kuota Auth dihitung per IP
  /// toko, lalu sesi diikat ke perangkat. Kegagalan ikat mencabut sesi baru.
  Future<void> completeLogin(String token, DeviceLoginResult result) async {
    await _client.auth.verifyOTP(
      type: OtpType.magiclink,
      tokenHash: result.tokenHash,
    );
    try {
      await _client.rpc(
        'bind_device_session',
        params: {'p_token_hash': hashToken(token)},
      );
    } catch (_) {
      await _client.auth.signOut(scope: SignOutScope.local);
      rethrow;
    }
  }

  Future<List<RegisteredDevice>> listDevices() async {
    final response = await _client.rpc('list_devices');
    return (response as List)
        .map((row) => RegisteredDevice.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Pendaftaran mengirim hash saja; login memakai token sebagai kredensial.
  Future<RegisteredDevice> registerDevice({
    required String name,
    required String password,
  }) async {
    await _refreshPasswordAmr(password);
    final token = _newToken();
    final response = await _client.rpc(
      'register_device',
      params: {'p_name': name, 'p_token_hash': hashToken(token)},
    );
    await _storage.saveToken(token);
    final map = Map<String, dynamic>.from(response as Map);
    return RegisteredDevice(id: map['device_id'] as String, name: name);
  }

  Future<void> revokeDevice(String id, {required String password}) async {
    await _refreshPasswordAmr(password);
    await _client.rpc('revoke_device', params: {'p_device_id': id});
  }

  Future<void> unlockDevice(String id, {required String password}) async {
    await _refreshPasswordAmr(password);
    await _client.rpc('unlock_device', params: {'p_device_id': id});
  }

  /// GoTrue menerbitkan sesi baru untuk akun yang sama dengan AMR kata sandi.
  Future<void> _refreshPasswordAmr(String password) async {
    final email = _client.auth.currentUser?.email;
    if (email == null || email.isEmpty) {
      throw const AuthException('Sesi tidak ditemukan. Masuk ulang.');
    }
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<Object?> _invoke(String name, Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(name, body: body);
      return response.data;
    } on FunctionException catch (error) {
      throw DeviceApiException(
        error.status,
        retryAfter: _retryAfter(error.details),
      );
    }
  }

  int? _retryAfter(Object? details) {
    if (details is! Map) return null;
    final raw = details['retry_after'];
    return raw is num ? raw.toInt() : null;
  }

  static String _newToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}

/// Hash token disimpan di server; perbandingan hash tidak membocorkan token.
String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();
