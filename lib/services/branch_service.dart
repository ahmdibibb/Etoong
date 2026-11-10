import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/branch.dart';

class BranchService {
  BranchService({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  Future<List<Branch>> fetchBranches() async {
    final response = await _client.rpc('list_authorized_branches');
    return (response as List)
        .map(
          (row) => Branch.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false);
  }

  Future<Branch> switchActiveBranch(String branchId) async {
    final response = await _client.rpc(
      'switch_active_branch',
      params: {'p_store_id': branchId},
    );
    return Branch.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<void> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
  }) async {
    await _client.rpc(
      'create_branch',
      params: {
        'p_name': name,
        'p_address': address,
        'p_phone': phone,
        'p_business_type': businessType,
        'p_inventory_enabled': inventoryEnabled,
      },
    );
  }

  Future<void> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
  }) async {
    await _client.rpc(
      'update_branch_profile',
      params: {
        'p_store_id': branchId,
        'p_name': name,
        'p_address': address,
        'p_phone': phone,
        'p_business_type': businessType,
        'p_inventory_enabled': inventoryEnabled,
      },
    );
  }
}
