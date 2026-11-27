/// Anggota tim dari RPC `list_team_members`.
///
/// [contactEmail] hanya untuk kontak. Email akun tidak dikirim oleh RPC.
class TeamMember {
  final String? employeeId;
  final String? userId;
  final String name;
  final String role;
  final List<String> branchNames;
  final List<String> branchIds;
  final bool isActive;
  final String status;
  final bool isInternal;
  final bool hasAccount;
  final String? position;
  final String? phone;
  final String? employeeNumber;
  final String? contactEmail;
  final String? homeStoreId;

  const TeamMember({
    required this.employeeId,
    required this.userId,
    required this.name,
    required this.role,
    required this.branchNames,
    required this.branchIds,
    required this.isActive,
    required this.status,
    required this.isInternal,
    required this.hasAccount,
    this.position,
    this.phone,
    this.employeeNumber,
    this.contactEmail,
    this.homeStoreId,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json) {
    final rawBranches = json['branch_names'];
    final rawBranchIds = json['branch_ids'];
    return TeamMember(
      employeeId: json['employee_id'] as String?,
      userId: json['user_id'] as String?,
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? json['name'] as String
          : 'Tanpa nama',
      role: json['role'] as String? ?? 'staff',
      branchNames: rawBranches is List
          ? rawBranches.map((value) => value.toString()).toList()
          : const [],
      branchIds: rawBranchIds is List
          ? rawBranchIds.map((value) => value.toString()).toList()
          : const [],
      isActive: json['is_active'] as bool? ?? false,
      status: json['status'] as String? ?? 'inactive',
      isInternal: json['is_internal'] as bool? ?? false,
      hasAccount: json['has_account'] as bool? ?? false,
      position: json['position'] as String?,
      phone: json['phone'] as String?,
      employeeNumber: json['employee_number'] as String?,
      contactEmail: json['contact_email'] as String?,
      homeStoreId: json['home_store_id'] as String?,
    );
  }
}
