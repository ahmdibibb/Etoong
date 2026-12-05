import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../widgets/app_badge.dart';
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
        decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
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
                      : AppColors.surfaceMuted,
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
                AppBadge(label: role, tone: AppBadgeTone.info),
                _statusBadge(member.status, status),
                if (!member.hasAccount)
                  const AppBadge(
                    label: 'Belum punya akun',
                    tone: AppBadgeTone.neutral,
                  ),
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

  Widget _statusBadge(String status, String label) {
    final tone = switch (status) {
      'active' => AppBadgeTone.success,
      'inactive' => AppBadgeTone.neutral,
      _ => AppBadgeTone.info,
    };
    return AppBadge(
      label: label,
      tone: tone,
      icon: teamStatusIcon(status),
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
