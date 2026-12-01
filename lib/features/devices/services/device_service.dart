import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../../../utils/app_error_message.dart';
import '../models/device_models.dart';
import 'device_storage.dart';

enum OwnerUnlinkResult { revoked, revokedLocallyOnly }

class DeviceOwnerUnlinkException implements Exception {
  const DeviceOwnerUnlinkException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Pemanggilan Edge Function perangkat dan RPC terautentikasi.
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
      await _closeIsolatedClient(isolated);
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
    if (_client.auth.currentUser?.id != employeeId) {
      throw const AuthException('Sesi karyawan belum berganti. Coba lagi.');
    }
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

  Future<void> pairDevice(String code) async {
    final token = _newToken();
    try {
      final response = await _invoke('device-pair', {
        'code': normalizePairingCode(code),
        'device_token_hash': hashToken(token),
      });
      if (response case {
        'device_id': final String id,
        'name': final String name,
        'store_id': final String storeId,
      } when id.isNotEmpty && name.isNotEmpty && storeId.isNotEmpty) {
        await _storage.saveToken(token, deviceId: id);
      } else {
        throw const FormatException('Respons pemasangan tidak lengkap');
      }
    } on DeviceApiException catch (error) {
      throw DevicePairingException(error.status, retryAfter: error.retryAfter);
    } catch (error) {
      throw DevicePairingException(isNetworkError(error) ? 0 : 500);
    }
  }

  Future<CreatedPairingCode> createPairingCode(
    String storeId,
    String password,
  ) async {
    await _refreshPasswordAmr(password);
    final result =
        await _client.rpc(
              'create_pairing_code',
              params: {'p_store_id': storeId},
            )
            as Map;
    return (
      id: result['id'] as String,
      code: result['code'] as String,
      expiresAt: DateTime.parse(result['expires_at'] as String),
      storeId: result['store_id'] as String,
    );
  }

  Future<List<PairingCode>> listPairingCodes(String storeId) async {
    final result =
        await _client.rpc('list_pairing_codes', params: {'p_store_id': storeId})
            as List;
    return result
        .map((row) => PairingCode.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<void> revokePairingCode(String id) async {
    await _client.rpc('revoke_pairing_code', params: {'p_code_id': id});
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

  /// Melepas perangkat dari `/device-login` atau layar kunci setelah verifikasi
  /// Pemilik lewat klien Auth terisolasi agar token lokal tidak terhapus saat gagal.
  Future<OwnerUnlinkResult> unlinkDeviceAsOwner({
    required String email,
    required String password,
    String? expectedStoreId,
  }) async {
    final trimmedEmail = email.trim();
    final isolated = _createIsolatedClient();
    try {
      try {
        await isolated.auth.signInWithPassword(
          email: trimmedEmail,
          password: password,
        );
      } on AuthException catch (error) {
        if (error.statusCode == '429' ||
            error.message.toLowerCase().contains('rate')) {
          throw const DeviceOwnerUnlinkException(
            'Terlalu banyak percobaan. Coba lagi nanti.',
          );
        }
        throw const DeviceOwnerUnlinkException('Email atau kata sandi salah.');
      } catch (error) {
        if (isNetworkError(error)) {
          throw const DeviceOwnerUnlinkException(
            'Koneksi bermasalah. Periksa internet lalu coba lagi.',
          );
        }
        throw const DeviceOwnerUnlinkException('Email atau kata sandi salah.');
      }

      final bool isOwner;
      try {
        if (expectedStoreId != null && expectedStoreId.isNotEmpty) {
          final rows = await isolated.rpc('list_authorized_branches');
          isOwner =
              rows is List &&
              rows.any(
                (row) =>
                    row is Map &&
                    row['id'] == expectedStoreId &&
                    row['role'] == 'owner',
              );
        } else {
          final role = await isolated.rpc('current_store_role');
          isOwner = role == 'owner';
        }
      } catch (error) {
        if (isNetworkError(error)) {
          throw const DeviceOwnerUnlinkException(
            'Koneksi bermasalah. Periksa internet lalu coba lagi.',
          );
        }
        if (error is PostgrestException && error.code == '42501') {
          throw const DeviceOwnerUnlinkException(
            'Hanya Pemilik yang dapat melepas perangkat.',
          );
        }
        throw const DeviceOwnerUnlinkException(
          'Tidak dapat memeriksa akun. Coba lagi.',
        );
      }

      if (!isOwner) {
        throw const DeviceOwnerUnlinkException(
          'Hanya Pemilik yang dapat melepas perangkat.',
        );
      }

      final deviceId = await _storage.readDeviceId();
      if (deviceId != null && deviceId.isNotEmpty) {
        try {
          await isolated.rpc(
            'revoke_device',
            params: {'p_device_id': deviceId},
          );
        } on PostgrestException catch (error) {
          if (error.code == '42501') {
            throw const DeviceOwnerUnlinkException(
              'Hanya Pemilik yang dapat melepas perangkat.',
            );
          }
          if (error.code == '53400') {
            throw DeviceOwnerUnlinkException(
              DeviceApiException(
                429,
                retryAfter: int.tryParse('${error.details ?? ''}'),
              ).message,
            );
          }
          throw const DeviceOwnerUnlinkException(
            'Tidak dapat mencabut perangkat di server. Coba lagi.',
          );
        } catch (error) {
          if (isNetworkError(error)) {
            throw const DeviceOwnerUnlinkException(
              'Koneksi bermasalah. Periksa internet lalu coba lagi.',
            );
          }
          throw const DeviceOwnerUnlinkException(
            'Tidak dapat mencabut perangkat di server. Coba lagi.',
          );
        }
        await _storage.clearToken();
        return OwnerUnlinkResult.revoked;
      }

      await _storage.clearToken();
      return OwnerUnlinkResult.revokedLocallyOnly;
    } finally {
      await _closeIsolatedClient(isolated);
    }
  }

  Future<void> _closeIsolatedClient(SupabaseClient isolated) async {
    try {
      await isolated.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Galat logout tidak boleh menutupi hasil aksi perangkat.
    } finally {
      await isolated.dispose();
    }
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
