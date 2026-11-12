/// Assignment satu karyawan ke satu cabang.
///
/// Sumber kebenaran ada di tabel `employee_branch_assignments`; home branch
/// karyawan selalu memiliki assignment aktif dan tidak dapat dinonaktifkan.
class EmployeeBranch {
  const EmployeeBranch({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.isActive,
    this.assignedAt,
  });

  final String id;
  final String storeId;
  final String storeName;
  final bool isActive;
  final DateTime? assignedAt;

  factory EmployeeBranch.fromJson(Map<String, dynamic> json) {
    final assignedAt = json['assigned_at'] as String?;
    return EmployeeBranch(
      id: json['id'] as String,
      storeId: json['store_id'] as String,
      storeName: json['store_name'] as String? ?? '',
      isActive: json['is_active'] as bool? ?? true,
      assignedAt: assignedAt == null ? null : DateTime.parse(assignedAt).toLocal(),
    );
  }

  EmployeeBranch copyWith({bool? isActive}) {
    return EmployeeBranch(
      id: id,
      storeId: storeId,
      storeName: storeName,
      isActive: isActive ?? this.isActive,
      assignedAt: assignedAt,
    );
  }
}
