import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../models/activity_log_entry.dart';

class ActivityLogRepository {
  ActivityLogRepository({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  Future<void> logCashierExit() async {
    await _client.rpc('log_cashier_exit');
  }

  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async {
    final rows = await _client.rpc(
      'list_activity_log',
      params: {
        'p_store_ids': storeIds,
        'p_actor_id': actorId,
        'p_actions': actions,
        'p_before_created_at': beforeCreatedAt?.toUtc().toIso8601String(),
        'p_before_id': beforeId,
        'p_limit': limit,
        'p_exclude_actions': excludeActions,
      },
    );
    return (rows as List)
        .map((row) => ActivityLogEntry.fromJson(row as Map<String, dynamic>))
        .toList();
  }
}
