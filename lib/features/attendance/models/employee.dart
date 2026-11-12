class Employee {
  final String id;
  final String name;
  final bool isActive;
  final DateTime createdAt;
  final String? storeId;
  final String? organizationId;

  const Employee({
    required this.id,
    required this.name,
    required this.isActive,
    required this.createdAt,
    this.storeId,
    this.organizationId,
  });

  factory Employee.fromJson(Map<String, dynamic> json) {
    return Employee(
      id: json['id'] as String,
      name: json['name'] as String,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      storeId: json['store_id'] as String?,
      organizationId: json['organization_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'is_active': isActive,
  };

  Employee copyWith({
    String? id,
    String? name,
    bool? isActive,
    DateTime? createdAt,
    String? storeId,
    String? organizationId,
  }) {
    return Employee(
      id: id ?? this.id,
      name: name ?? this.name,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      storeId: storeId ?? this.storeId,
      organizationId: organizationId ?? this.organizationId,
    );
  }
}
