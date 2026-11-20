import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../models/business_onboarding.dart';

class BusinessOnboardingRepository {
  BusinessOnboardingRepository({SupabaseClient? client})
    : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  Future<BusinessOnboarding> fetch() async {
    final response = await _client.rpc('get_business_onboarding');
    return BusinessOnboarding.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Langkah 1/2. Server menulis profil pemilik, toko, organisasi, dan
  /// menerapkan template kategori kelompok dalam satu transaksi.
  Future<BusinessOnboarding> saveBusinessInfo({
    required String ownerName,
    required String businessName,
    required String businessType,
    String? province,
    String? city,
    String? address,
    String? phone,
  }) async {
    final response = await _client.rpc(
      'save_business_info',
      params: {
        'p_owner_name': ownerName,
        'p_business_name': businessName,
        'p_business_type': businessType,
        'p_province': province,
        'p_city': city,
        'p_address': address,
        'p_phone': phone,
      },
    );
    return BusinessOnboarding.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Langkah 2/2.
  Future<BusinessOnboarding> saveInitialSettings({
    required bool inventoryEnabled,
    required bool taxEnabled,
    double? taxRate,
  }) async {
    final response = await _client.rpc(
      'save_initial_settings',
      params: {
        'p_inventory_enabled': inventoryEnabled,
        'p_tax_enabled': taxEnabled,
        'p_tax_rate': taxRate,
      },
    );
    return BusinessOnboarding.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  Future<BusinessOnboarding> complete() async {
    final response = await _client.rpc('complete_business_onboarding');
    return BusinessOnboarding.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }
}