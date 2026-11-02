import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/supabase_config.dart';

class BootstrapService {
  static const manifestVersion = 1;
  static const taskProfile = 'profile';
  static const taskStore = 'store';
  static const requiredTasks = <String>{taskProfile, taskStore};

  String _prefix(String userId, String storeId) =>
      'bootstrap_v$manifestVersion.${userId}_$storeId';

  Future<bool> isReady(String userId, String storeId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('${_prefix(userId, storeId)}.ready') ?? false;
  }

  Future<void> clearForUser(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where(
      (key) => key.startsWith('bootstrap_v') && key.contains('${userId}_'),
    );
    for (final key in keys.toList()) {
      await prefs.remove(key);
    }
  }

  Future<void> runTask({
    required String taskId,
    required String userId,
    required String storeId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = _prefix(userId, storeId);
    if (taskId == taskProfile) {
      final data = await SupabaseConfig.client
          .from('profiles')
          .select('id, full_name, email, store_id')
          .eq('id', userId)
          .single();
      if (data['store_id'] != storeId) {
        throw StateError('Profil tidak terhubung ke toko aktif');
      }
      await prefs.setBool('$prefix.profile.complete', true);
      return;
    }
    if (taskId == taskStore) {
      final data = await SupabaseConfig.client
          .from('stores')
          .select(
            'id, name, business_type, address, phone, tax_enabled, tax_rate, '
            'inventory_enabled, onboarding_state, updated_at',
          )
          .eq('id', storeId)
          .single();
      if (data['id'] != storeId || data['business_type'] == null) {
        throw StateError('Konfigurasi toko belum valid');
      }
      await prefs.setBool('$prefix.store.complete', true);
      return;
    }
    throw ArgumentError.value(taskId, 'taskId', 'Task bootstrap tidak dikenal');
  }

  Future<void> markReady(String userId, String storeId) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = _prefix(userId, storeId);
    if (prefs.getBool('$prefix.profile.complete') != true ||
        prefs.getBool('$prefix.store.complete') != true) {
      throw StateError('Cache bootstrap belum lengkap');
    }
    await prefs.remove('$prefix.profile');
    await prefs.remove('$prefix.store');
    await prefs.setBool('$prefix.ready', true);
  }
}
