import '../../../config/supabase_config.dart';
import '../../../utils/app_logger.dart';
import '../models/pin_models.dart';

/// RPC PIN akun (server menyimpan hash dan hitungan).
class PinRepository {
  final _supabase = SupabaseConfig.client;

  Future<MyPinStatus> getStatus() async {
    final result = await _supabase.rpc('get_my_pin_status');
    return MyPinStatus.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<void> ensureOwnerDefaultPin() async {
    await _supabase.rpc('ensure_owner_default_pin');
  }

  /// Membuat PIN pertama kali.
  Future<void> setPin(String pin) async {
    await _supabase.rpc('set_my_pin', params: {'p_new_pin': pin});
    AppLogger.info('PIN akun dibuat', tag: 'PinRepository');
  }

  /// Ganti PIN sendiri; PIN lama salah dikembalikan sebagai hasil biasa.
  Future<PinCheckResult> changePin(String oldPin, String newPin) async {
    final result = await _supabase.rpc(
      'change_my_pin',
      params: {'p_old_pin': oldPin, 'p_new_pin': newPin},
    );
    AppLogger.info('PIN akun diganti', tag: 'PinRepository');
    return PinCheckResult.fromJson(Map<String, dynamic>.from(result as Map));
  }

  /// Verifikasi PIN pelaku. Bila [purpose] terisi, server menerbitkan bukti
  /// sekali pakai 60 detik (mis. 'reset_pin').
  Future<PinCheckResult> verify(String pin, {String? purpose}) async {
    final result = await _supabase.rpc(
      'verify_my_pin',
      params: {'p_pin': pin, 'p_purpose': purpose},
    );
    return PinCheckResult.fromJson(Map<String, dynamic>.from(result as Map));
  }

  /// Pemulihan PIN setelah masuk ulang dengan kata sandi.
  Future<void> recover(String newPin) async {
    await _supabase.rpc('recover_my_pin', params: {'p_new_pin': newPin});
    AppLogger.info('PIN akun dipulihkan', tag: 'PinRepository');
  }

  /// Reset PIN pengguna lain di toko yang sama (butuh bukti 'reset_pin').
  Future<void> resetUserPin(String userId, String newPin) async {
    await _supabase.rpc(
      'reset_user_pin',
      params: {'p_user_id': userId, 'p_new_pin': newPin},
    );
    AppLogger.info('PIN pengguna $userId direset', tag: 'PinRepository');
  }
}
