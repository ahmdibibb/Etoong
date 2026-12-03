import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/branch.dart';
import '../utils/app_error_message.dart';

typedef CatalogCopyResult = ({int copied, bool alreadyCopied});

String branchWizardErrorMessage(Object error) {
  if (error is TimeoutException) return 'Koneksi habis waktu.';
  if (isNetworkError(error)) return 'Tidak ada koneksi.';
  return switch (error) {
    PostgrestException(
      code: '42501',
      message: 'Sesi perangkat sudah dicabut',
    ) =>
      'Sesi Anda berakhir. Masuk lagi.',
    PostgrestException(code: '42501') =>
      'Hanya Pemilik yang bisa melakukan ini.',
    PostgrestException(
      code: '23514',
      message: 'Katalog cabang tujuan sudah berisi produk',
    ) =>
      'Katalog tujuan sudah berisi produk.',
    AuthException() => 'Sesi Anda berakhir. Masuk lagi.',
    _ => 'Terjadi kesalahan. Coba lagi.',
  };
}

class BranchService {
  BranchService({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  Future<List<Branch>> fetchBranches() async {
    final response = await _client.rpc('list_authorized_branches');
    return (response as List)
        .map((row) => Branch.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList(growable: false);
  }

  Future<List<Branch>> fetchOrganizationBranches() async {
    final response = await _client.rpc('list_organization_branches');
    return (response as List)
        .map(
          (row) => Branch.fromJson({
            ...Map<String, dynamic>.from(row as Map),
            'role': 'owner',
            'can_manage': true,
          }),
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

  Future<Branch> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool? taxEnabled,
    double? taxRate,
  }) async {
    final response = await _client
        .rpc(
          'create_branch',
          params: {
            'p_name': name,
            'p_address': address,
            'p_phone': phone,
            'p_business_type': businessType,
            'p_inventory_enabled': inventoryEnabled,
            'p_province': province,
            'p_city': city,
            'p_tax_enabled': taxEnabled,
            'p_tax_rate': taxRate,
          },
        )
        .retry(enabled: false, requestTimeout: const Duration(seconds: 30));
    return Branch.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<CatalogCopyResult> copyCatalog(String from, String to) async {
    final response = await _client
        .rpc('copy_catalog', params: {'p_from_store': from, 'p_to_store': to})
        .retry(requestTimeout: const Duration(seconds: 30));
    final data = response as Map;
    if (data['ok'] != true) throw StateError('copy_catalog did not succeed');
    return (
      copied: data['copied'] as int,
      alreadyCopied: data['already_copied'] as bool,
    );
  }

  Future<void> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool setRegion = false,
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
        'p_province': province,
        'p_city': city,
        'p_set_region': setRegion,
      },
    );
  }

  Future<String> updateOrganizationProfile({
    required String organizationId,
    required String name,
  }) async {
    final response = await _client.rpc(
      'update_organization_profile',
      params: {'p_organization_id': organizationId, 'p_name': name},
    );
    return (response as Map)['name'] as String? ?? name;
  }

  Future<void> setBranchActive({
    required String branchId,
    required bool isActive,
  }) async {
    await _client.rpc(
      'set_branch_active',
      params: {'p_store_id': branchId, 'p_is_active': isActive},
    );
  }
}
