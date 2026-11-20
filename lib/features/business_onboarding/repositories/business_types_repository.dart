import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../models/business_type.dart';

class BusinessTypesRepository {
  BusinessTypesRepository({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  Future<BusinessTypesCatalog> fetchCatalog() async {
    final response = await _client.rpc('list_business_types');
    return BusinessTypesCatalog.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  Future<StoreSetupDefaults> fetchSetupDefaults() async {
    final response = await _client.rpc('get_store_setup_defaults');
    return StoreSetupDefaults.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Menambah kategori template kelompok toko. Pemanggilan ulang tidak
  /// menambah baris, jadi hasil `0` berarti tidak ada yang perlu ditambah.
  Future<Map<String, dynamic>> applyTemplate({String? storeId}) async {
    final response = await _client.rpc(
      'apply_business_template',
      params: {'p_store_id': storeId},
    );
    return Map<String, dynamic>.from(response as Map);
  }
}
