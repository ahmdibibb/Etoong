class Branch {
  const Branch({
    required this.id,
    required this.organizationId,
    required this.organizationName,
    required this.name,
    this.address,
    this.phone,
    this.businessType,
    this.businessTypeCode,
    this.province,
    this.city,
    this.taxEnabled,
    this.taxRate,
    required this.inventoryEnabled,
    required this.isActive,
    required this.role,
    required this.isCurrent,
    required this.canManage,
  });

  final String id;
  final String? organizationId;
  final String organizationName;
  final String name;
  final String? address;
  final String? phone;
  final String? businessType;

  /// Kode baru dari tabel `business_types`; klien baru membaca kolom ini.
  final String? businessTypeCode;
  final String? province;
  final String? city;
  final bool? taxEnabled;
  final double? taxRate;
  final bool inventoryEnabled;
  final bool isActive;
  final String role;
  final bool isCurrent;
  final bool canManage;

  factory Branch.fromJson(Map<String, dynamic> json) {
    return Branch(
      id: json['id'] as String,
      organizationId: json['organization_id'] as String?,
      organizationName: json['organization_name'] as String? ?? '',
      name: json['name'] as String,
      address: json['address'] as String?,
      phone: json['phone'] as String?,
      businessType: json['business_type'] as String?,
      businessTypeCode: json['business_type_code'] as String?,
      province: json['province'] as String?,
      city: json['city'] as String?,
      taxEnabled: json['tax_enabled'] as bool?,
      taxRate: (json['tax_rate'] as num?)?.toDouble(),
      inventoryEnabled: json['inventory_enabled'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      role: json['role'] as String? ?? '',
      isCurrent: json['is_current'] as bool? ?? false,
      canManage: json['can_manage'] as bool? ?? false,
    );
  }

  Branch copyWith({
    bool? isActive,
    bool? isCurrent,
    String? organizationId,
    String? organizationName,
    String? name,
    String? address,
    String? phone,
    String? businessType,
    String? businessTypeCode,
    String? province,
    String? city,
    bool clearProvince = false,
    bool clearCity = false,
    bool? taxEnabled,
    double? taxRate,
    bool? inventoryEnabled,
    String? role,
    bool? canManage,
  }) {
    return Branch(
      id: id,
      organizationId: organizationId ?? this.organizationId,
      organizationName: organizationName ?? this.organizationName,
      name: name ?? this.name,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      businessType: businessType ?? this.businessType,
      businessTypeCode: businessTypeCode ?? this.businessTypeCode,
      province: clearProvince ? null : (province ?? this.province),
      city: clearCity ? null : (city ?? this.city),
      taxEnabled: taxEnabled ?? this.taxEnabled,
      taxRate: taxRate ?? this.taxRate,
      inventoryEnabled: inventoryEnabled ?? this.inventoryEnabled,
      isActive: isActive ?? this.isActive,
      role: role ?? this.role,
      isCurrent: isCurrent ?? this.isCurrent,
      canManage: canManage ?? this.canManage,
    );
  }
}
