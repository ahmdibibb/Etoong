/// Anggota toko beserta perannya (tabel `public.store_members`).
class StoreMember {
  final String storeId;
  final String userId;
  final String role;
  final bool isActive;
  final DateTime createdAt;

  /// Data profil (diisi bila query menyertakan join).
  final String? fullName;
  final String? email;

  const StoreMember({
    required this.storeId,
    required this.userId,
    required this.role,
    this.isActive = true,
    required this.createdAt,
    this.fullName,
    this.email,
  });

  factory StoreMember.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'];
    final profileMap = profile is Map
        ? Map<String, dynamic>.from(profile)
        : const <String, dynamic>{};

    return StoreMember(
      storeId: json['store_id'] as String,
      userId: json['user_id'] as String,
      role: json['role'] as String,
      isActive: json['is_active'] as bool? ?? true,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      fullName: profileMap['full_name'] as String?,
      email: profileMap['email'] as String?,
    );
  }

  String get displayName {
    final name = fullName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final mail = email?.trim() ?? '';
    if (mail.isNotEmpty) return mail;
    return 'Pengguna';
  }

  StoreMember copyWith({
    String? role,
    bool? isActive,
    String? fullName,
    String? email,
  }) {
    return StoreMember(
      storeId: storeId,
      userId: userId,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
    );
  }
}

/// Hasil gabungan peran + izin efektif pengguna pada toko aktif.
class StoreAccess {
  final String role;
  final Set<String> permissions;

  const StoreAccess({required this.role, required this.permissions});

  static const StoreAccess empty = StoreAccess(role: '', permissions: {});

  bool can(String permission) => permissions.contains(permission);

  bool get canAny => permissions.isNotEmpty;

  String get roleLabel => role.isEmpty ? 'Tanpa akses' : role;
}
