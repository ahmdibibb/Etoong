class Employee {
  final String id;
  final String name;
  final String pin; // disimpan, JANGAN tampilkan di UI
  final bool isActive;
  final DateTime createdAt;

  const Employee({
    required this.id,
    required this.name,
    required this.pin,
    required this.isActive,
    required this.createdAt,
  });

  factory Employee.fromJson(Map<String, dynamic> json) {
    return Employee(
      id: json['id'] as String,
      name: json['name'] as String,
      pin: json['pin'] as String? ?? '',
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'pin': pin,
    'is_active': isActive,
  };

  Employee copyWith({
    String? id,
    String? name,
    String? pin,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return Employee(
      id: id ?? this.id,
      name: name ?? this.name,
      pin: pin ?? this.pin,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
