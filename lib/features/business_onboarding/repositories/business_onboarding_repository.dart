import '../../../config/supabase_config.dart';
import '../models/business_onboarding.dart';

class BusinessOnboardingRepository {
  final _client = SupabaseConfig.client;

  Future<BusinessOnboarding> fetch() async {
    final response = await _client.rpc('get_business_onboarding');
    return BusinessOnboarding.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  Future<BusinessOnboarding> saveBusinessType(String businessType) async {
    final response = await _client.rpc(
      'save_business_type',
      params: {'p_business_type': businessType},
    );
    return BusinessOnboarding.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  Future<BusinessOnboarding> saveBusinessProfile({
    required String name,
    String? address,
    String? phone,
    String? yearsInBusiness,
  }) async {
    final response = await _client.rpc(
      'save_business_profile',
      params: {
        'p_name': name,
        'p_address': address,
        'p_phone': phone,
        'p_years_in_business': yearsInBusiness,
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
