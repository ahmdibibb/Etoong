enum BusinessSetupStep {
  needsBusinessType,
  needsBusinessProfile,
  needsInitialSync,
  ready,
}

class BusinessOnboarding {
  const BusinessOnboarding({
    required this.profileId,
    required this.fullName,
    required this.email,
    required this.storeId,
    required this.storeName,
    required this.step,
    this.businessType,
    this.businessTypeCode,
    this.province,
    this.city,
    this.address,
    this.phone,
    this.yearsInBusiness,
    this.completedAt,
  });

  final String profileId;
  final String fullName;
  final String email;
  final String storeId;
  final String storeName;

  /// Proyeksi kode lama dari server, dipertahankan untuk build lama.
  final String? businessType;

  /// Kode baru dari `business_types`; klien baru membaca kolom ini.
  final String? businessTypeCode;
  final String? province;
  final String? city;
  final String? address;
  final String? phone;
  final String? yearsInBusiness;
  final BusinessSetupStep step;
  final DateTime? completedAt;

  factory BusinessOnboarding.fromJson(Map<String, dynamic> json) {
    return BusinessOnboarding(
      profileId: json['profile_id'] as String,
      fullName: (json['full_name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      storeId: json['store_id'] as String,
      storeName: (json['store_name'] as String?) ?? '',
      businessType: json['business_type'] as String?,
      businessTypeCode:
          (json['business_type_code'] as String?) ?? json['business_type'] as String?,
      province: json['province'] as String?,
      city: json['city'] as String?,
      address: json['address'] as String?,
      phone: json['phone'] as String?,
      yearsInBusiness: json['years_in_business'] as String?,
      step: _stepFromDatabase(json['onboarding_state'] as String?),
      completedAt: DateTime.tryParse(
        (json['onboarding_completed_at'] as String?) ?? '',
      ),
    );
  }

  static BusinessSetupStep _stepFromDatabase(String? value) {
    return switch (value) {
      'needs_business_profile' => BusinessSetupStep.needsBusinessProfile,
      'needs_initial_sync' => BusinessSetupStep.needsInitialSync,
      'ready' => BusinessSetupStep.ready,
      _ => BusinessSetupStep.needsBusinessType,
    };
  }
}