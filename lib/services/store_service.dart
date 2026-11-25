import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../utils/app_logger.dart';

/// Sumber kebenaran untuk data toko (outlet).
///
/// Semua setting toko yang bersifat bisnis — nama, alamat, telepon, pajak,
/// dan status inventaris — disimpan di tabel `stores` di Supabase, bukan di
/// SharedPreferences. Dengan begitu setting mengikuti toko (bukan perangkat)
/// dan konsisten di semua perangkat.
class StoreService {
  SupabaseClient get _client => SupabaseConfig.client;

  static const String _columns =
      'id, name, address, phone, tax_enabled, tax_rate, '
      'inventory_enabled, owner_id, business_type, years_in_business, '
      'auto_lock_minutes, show_owner_in_pos, '
      'onboarding_state, onboarding_completed_at, created_at, updated_at';

  /// Tolong baca toko dari `profiles.store_id` milik user yang login.
  /// RLS pada `stores` memfilter baris yang bukan milik user.
  Future<Map<String, dynamic>?> fetchCurrentStore() async {
    try {
      final profile = await _client
          .from(SupaTables.profiles)
          .select('store_id')
          .eq('id', _client.auth.currentUser?.id ?? '')
          .maybeSingle();

      final storeId = profile?['store_id'] as String?;
      if (storeId == null) return null;

      final response = await _client
          .from(SupaTables.stores)
          .select(_columns)
          .eq('id', storeId)
          .maybeSingle();

      return response;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching current store',
        tag: 'StoreService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Update data toko aktif. Hanya kolom yang dikirim yang berubah.
  Future<void> updateStore(String storeId, Map<String, dynamic> data) async {
    if (storeId.isEmpty) {
      throw Exception('Toko aktif tidak ditemukan');
    }
    try {
      await _client
          .from(SupaTables.stores)
          .update({...data, 'updated_at': DateTime.now().toIso8601String()})
          .eq('id', storeId);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error updating store',
        tag: 'StoreService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
