class Register {
  final String id;
  final String storeId;
  final String code;
  final String name;
  final bool isActive;
  final String? activeShiftId;
  final String? activeShiftOwnerId;

  const Register({
    required this.id,
    required this.storeId,
    required this.code,
    required this.name,
    required this.isActive,
    this.activeShiftId,
    this.activeShiftOwnerId,
  });

  factory Register.fromJson(Map<String, dynamic> json) {
    return Register(
      id: json['id'] as String,
      storeId: json['store_id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
      isActive: json['is_active'] as bool? ?? false,
      activeShiftId: json['active_shift_id'] as String?,
      activeShiftOwnerId: json['active_shift_owner_id'] as String?,
    );
  }

  bool get hasOpenShift => activeShiftId != null;

  String get label => '$code · $name';
}
