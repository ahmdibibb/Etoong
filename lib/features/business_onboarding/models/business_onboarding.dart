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
  final String? businessType;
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

class BusinessTypeOption {
  const BusinessTypeOption({
    required this.value,
    required this.label,
    required this.description,
  });

  final String value;
  final String label;
  final String description;
}

const businessTypeOptions = <BusinessTypeOption>[
  BusinessTypeOption(
    value: 'culinary_cafe',
    label: 'Kuliner / Kafe',
    description: 'Makanan, minuman, restoran, dan kedai kopi',
  ),
  BusinessTypeOption(
    value: 'retail_store',
    label: 'Retail / Toko',
    description: 'Fashion, kebutuhan rumah, dan toko umum',
  ),
  BusinessTypeOption(
    value: 'minimarket',
    label: 'Minimarket',
    description: 'Toko kelontong dan kebutuhan harian',
  ),
  BusinessTypeOption(
    value: 'services',
    label: 'Jasa',
    description: 'Layanan profesional dan usaha berbasis jasa',
  ),
  BusinessTypeOption(
    value: 'other',
    label: 'Lainnya',
    description: 'Jenis usaha lain yang belum tercantum',
  ),
];
