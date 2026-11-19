/// Anggota tim dari RPC `list_team_members`.
///
/// Email sintetis `@etoong.internal` tidak pernah dimodelkan: server tidak
/// mengirimkannya dan UI tidak boleh menampilkannya.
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
    );
  }
}
