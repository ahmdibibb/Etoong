class Branch {
  const Branch({
    required this.id,
    required this.organizationId,
    required this.organizationName,
    required this.name,
    this.address,
    this.phone,
    this.businessType,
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
    String? organizationName,
    String? name,
    String? address,
    String? phone,
    String? businessType,
    bool? inventoryEnabled,
    String? role,
    bool? canManage,
  }) {
    return Branch(
      id: id,
      organizationId: organizationId,
      organizationName: organizationName ?? this.organizationName,
      name: name ?? this.name,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      businessType: businessType ?? this.businessType,
      inventoryEnabled: inventoryEnabled ?? this.inventoryEnabled,
      isActive: isActive ?? this.isActive,
      role: role ?? this.role,
      isCurrent: isCurrent ?? this.isCurrent,
      canManage: canManage ?? this.canManage,
    );
  }
}
