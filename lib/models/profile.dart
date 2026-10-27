class Profile {
  final String id;
  final String fullName;
  final String email;

  /// profiles.store_id — toko aktif tempat user ini terikat.
  final String? storeId;
  final DateTime createdAt;

  Profile({
    required this.id,
    required this.fullName,
    required this.email,
    this.storeId,
    required this.createdAt,
  });

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      email: json['email'] as String,
      storeId: json['store_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': fullName,
    'email': email,
    'store_id': storeId,
  };
}
