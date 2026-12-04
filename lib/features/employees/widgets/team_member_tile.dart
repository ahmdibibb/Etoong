import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../models/team_member.dart';

const _teamRoleLabels = <String, String>{
  'owner': 'Pemilik',
  'manager': 'Manajer',
  'cashier': 'Kasir',
  'warehouse': 'Gudang',
  'staff': 'Staf (tidak dipakai lagi)',
};

const teamStatusLabels = <String, String>{
  'active': 'Aktif',
  'inactive': 'Nonaktif',
  'must_change_pin': 'Belum ganti PIN',
  'locked': 'Terkunci',
};

IconData teamStatusIcon(String status) => switch (status) {
  'active' => Icons.check_circle_outline,
  'inactive' => Icons.pause_circle_outline,
  'must_change_pin' => Icons.key_outlined,
  'locked' => Icons.lock_outline,
  _ => Icons.info_outline,
};

class TeamMemberTile extends StatelessWidget {
  const TeamMemberTile({
    super.key,
    required this.member,
    required this.canManage,
    required this.onEditAccess,
    required this.onResetPin,
    required this.onToggleActive,
    required this.onLink,
    this.onEditProfile,
    this.branchNames = const {},
    this.viewingStoreId,
  });

  final TeamMember member;
  final bool canManage;
  final VoidCallback onEditAccess;
  final VoidCallback onResetPin;
  final VoidCallback onToggleActive;
  final VoidCallback onLink;
  final VoidCallback? onEditProfile;
  final Map<String, String> branchNames;
  final String? viewingStoreId;

  @override
  Widget build(BuildContext context) {
    final role =
        _teamRoleLabels[member.role] ??
        (member.role.isEmpty ? 'Tanpa peran' : member.role);
    final status = teamStatusLabels[member.status] ?? member.status;
    final home = member.homeStoreId;
    final names = {
      for (
        var i = 0;
        i < member.branchIds.length && i < member.branchNames.length;
        i++
      )
        member.branchIds[i]: member.branchNames[i],
      ...branchNames,
    };
    final otherOutlets = [
      for (final id in member.branchIds)
        if (id != home && id != viewingStoreId) names[id] ?? 'Outlet',
    ];
    final initials = member.name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final position = member.position?.trim() ?? '';
    final details = [
      if (home != null && viewingStoreId != null && home != viewingStoreId)
        'Asal: ${names[home] ?? 'Outlet asal'}',
      if (otherOutlets.isNotEmpty) 'Juga di: ${otherOutlets.join(', ')}',
      if (member.role != 'owner') ...[
        if (member.employeeNumber case final number? when number.isNotEmpty)
          'NIP $number',
        if (position.isNotEmpty) position,
      ],
    ];

    return Semantics(
      container: true,
      label: '${member.name}, $role, $status',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: member.isActive
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : AppColors.surfaceLight,
                  child: Text(
                    initials,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: member.isActive
                          ? AppColors.primary
                          : AppColors.primarySoft,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      for (final detail in details)
                        Text(
                          detail,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (canManage) _buildMenu(context),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _RoleChip(label: role),
                _StatusChip(status: member.status, label: status),
                if (!member.hasAccount) const _Badge(text: 'Belum punya akun'),
              ],
            ),
            if (member.role == 'staff') ...[
              const SizedBox(height: AppTheme.spacingSm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warningSurface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Wrap(
                  spacing: AppTheme.spacingSm,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Peran Staf tidak dipakai lagi.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.onWarningSurface,
                      ),
                    ),
                    if (canManage && member.hasAccount)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: onEditAccess,
                        child: const Text('Ganti peran'),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMenu(BuildContext context) {
    final employeeId = member.employeeId;
    if (employeeId == null) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: 'Aksi ${member.name}',
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        visualDensity: VisualDensity.standard,
      ),
      icon: const Icon(Icons.more_vert, semanticLabel: 'Aksi karyawan'),
      onSelected: (value) => switch (value) {
        'profile' => onEditProfile?.call(),
        'link' => onLink(),
        'access' => onEditAccess(),
        'pin' => onResetPin(),
        'toggle' => onToggleActive(),
        _ => null,
      },
      itemBuilder: (context) => [
        if (onEditProfile != null)
          const PopupMenuItem(value: 'profile', child: Text('Ubah data')),
        if (!member.hasAccount)
          const PopupMenuItem(value: 'link', child: Text('Buat akun')),
        if (member.hasAccount)
          const PopupMenuItem(
            value: 'access',
            child: Text('Ubah peran & cabang'),
          ),
        const PopupMenuItem(value: 'pin', child: Text('Reset PIN')),
        PopupMenuItem(
          value: 'toggle',
          child: Text(member.isActive ? 'Nonaktifkan' : 'Aktifkan'),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.label});

  final String status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final active = status == 'active';
    final inactive = status == 'inactive';
    final color = active
        ? const Color(0xFF15803D)
        : (inactive ? AppColors.primarySoft : AppColors.primary);
    final background = active
        ? AppColors.successSurface
        : (inactive
              ? AppColors.surfaceLight
              : AppColors.primary.withValues(alpha: 0.12));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(teamStatusIcon(status), size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.accentSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: AppColors.accent,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, color: AppColors.primarySoft),
      ),
    );
  }
}
