import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../models/business_overview.dart';

class BusinessOverviewRepository {
  BusinessOverviewRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? SupabaseConfig.client;

  Future<BusinessOverview> fetchOverview({int days = 7}) async {
    final data = await _supabase.rpc(
      'get_business_overview',
      params: {'p_days': days},
    );
    if (data is Map) {
      return BusinessOverview.fromJson(Map<String, dynamic>.from(data));
    }
    throw StateError('Format ringkasan usaha tidak valid');
  }
}
