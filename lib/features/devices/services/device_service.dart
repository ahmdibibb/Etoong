import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../../../services/branch_service.dart';
import '../models/device_models.dart';
import 'device_storage.dart';

/// Pemanggilan perangkat: dua Edge Function publik dan RPC terautentikasi.
class DeviceService {
  DeviceService({
    SupabaseClient? client,
    DeviceStorage? storage,
    SupabaseClient Function()? createIsolatedClient,
  }) : _client = client ?? SupabaseConfig.client,
       _storage = storage ?? DeviceStorage(),
       _createIsolatedClient = createIsolatedClient ?? _isolatedClient;

  final SupabaseClient _client;
  final DeviceStorage _storage;
  final SupabaseClient Function() _createIsolatedClient;

  Future<List<DeviceEmployee>> fetchEmployees(String token) async =>
      (await fetchRoster(token)).employees;

  Future<DeviceRoster> fetchRoster(String token) async {
    final data = await _invoke('device-employees', {'device_token': token});
    final rows = data is Map ? data['employees'] : data;
    return (
      storeId: data is Map ? data['store_id'] as String? : null,
      employees: (rows as List? ?? const [])
          .map((row) => DeviceEmployee.fromJson(Map<String, dynamic>.from(row)))
          .toList(),
    );
  }

  static SupabaseClient _isolatedClient() => SupabaseClient(
    SupabaseConfig.supabaseUrl,
    SupabaseConfig.supabaseAnonKey,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  Future<String> loginBranchOwner({
    required String storeId,
    required String email,
    required String password,
    required bool Function() isStillActive,
  }) async {
    final isolated = _createIsolatedClient();
    try {
      final auth = await isolated.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = auth.user;
      final refresh = auth.session?.refreshToken;
      if (user == null || refresh == null || user.emailConfirmedAt == null) {
        throw const AuthException('Email Pemilik belum terverifikasi.');
      }
      final branch = await isolated
          .from('stores')
          .select('owner_id')
          .eq('id', storeId)
          .maybeSingle();
      if (branch?['owner_id'] != user.id) {
        throw const AuthException('Gunakan akun Pemilik cabang perangkat ini.');
      }
      if (!isStillActive()) throw const AuthException('Sesi kasir berubah.');
      await BranchService(client: isolated).switchActiveBranch(storeId);
      if (!isStillActive()) throw const AuthException('Sesi kasir berubah.');
      await _client.auth.setSession(refresh);
      return user.id;
    } finally {
      await isolated.dispose();
    }
  }

  Future<void> verifyCurrentPassword(String password) async {
    final current = _client.auth.currentUser;
    final email = current?.email;
    if (current == null || email == null) {
      throw const AuthException('Sesi tidak ditemukan. Masuk ulang.');
    }
    final isolated = _createIsolatedClient();
    try {
      final auth = await isolated.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (auth.user?.id != current.id ||
          _client.auth.currentUser?.id != current.id) {
        throw const AuthException('Sesi pengguna berubah.');
      }
    } finally {
      await isolated.dispose();
    }
  }

  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async {
    final data = await _invoke('device-login', {
      'device_token': token,
      'employee_id': employeeId,
      'pin': pin,
    });
    final refreshToken = (data as Map)['refresh_token'] as String;
    await _client.auth.setSession(refreshToken);
  }

  Future<List<RegisteredDevice>> listDevices() async {
    final response = await _client.rpc('list_devices');
    return (response as List)
        .map((row) => RegisteredDevice.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Pendaftaran mengirim hash saja; login memakai token sebagai kredensial.
  ///
  /// `name` dan `password` opsional: tanpa keduanya server memakai nama
  /// otomatis dan sesi email yang baru Masuk (jalur perangkat pertama).
  Future<RegisteredDevice> registerDevice({
    String? name,
    String? password,
  }) async {
    if (password != null) await _refreshPasswordAmr(password);
    final token = _newToken();
    final response = await _client.rpc(
      'register_device',
      params: {'p_name': name, 'p_token_hash': hashToken(token)},
    );
    final map = Map<String, dynamic>.from(response as Map);
    final device = RegisteredDevice(
      id: map['device_id'] as String,
      name: map['name'] as String,
    );
    await _storage.saveToken(token, deviceId: device.id);
    return device;
  }

  /// `false` berarti pencabutan tersimpan, tetapi penghapusan sesi Auth gagal.
  Future<bool> revokeDevice(String id, {required String password}) async {
    await _refreshPasswordAmr(password);
    final response = await _client.rpc(
      'revoke_device',
      params: {'p_device_id': id},
    );
    return response is Map && response['sessions_deleted'] == true;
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
