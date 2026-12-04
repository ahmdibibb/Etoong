import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/employees/models/team_member.dart';
import '../../../models/branch.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/anchored_select.dart';
import '../../../widgets/app_page.dart';
import '../models/activity_log_entry.dart';
import '../providers/activity_log_provider.dart';

class ActivityLogScreen extends ConsumerWidget {
  const ActivityLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canProvider(Perm.reportsView))) {
      return const AppPage(
        title: 'Log Aktivitas',
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Anda tidak memiliki izin untuk melihat log aktivitas.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final state = ref.watch(activityLogProvider);
    final scope = ref.watch(activityLogScopeProvider);
    final visibleBranches =
        ref.watch(branchesProvider).asData?.value ?? const <Branch>[];
    final activeBranch = visibleBranches
        .where((branch) => branch.isCurrent)
        .firstOrNull;
    final branches = [
      for (final branch in visibleBranches)
        if (branch.isActive &&
            activeBranch != null &&
            branch.organizationId == activeBranch.organizationId &&
            (Perm.rolePermissions[branch.role]?.contains(Perm.reportsView) ??
                false))
          branch,
    ];
    final disconnected = ref.watch(isOfflineProvider);
    final networkError = state.error != null && isNetworkError(state.error!);
    final offline = disconnected || networkError;

    final storeId = scope?.deviceStoreId ?? state.selectedStoreId;
    final teamIds =
        !disconnected &&
            scope != null &&
            ref.watch(canProvider(Perm.staffManage))
        ? [
            for (final branch in branches)
              if ((storeId == null || branch.id == storeId) &&
                  (Perm.rolePermissions[branch.role]?.contains(
                        Perm.staffManage,
                      ) ??
                      false))
                branch.id,
          ]
        : const <String>[];
    final teams = [
      for (final id in teamIds) ref.watch(activityLogTeamProvider(id)),
    ];
    final actorOptions = _collectActors(
      [for (final team in teams) ...?team.asData?.value],
      [
        if (storeId == null ||
            teams.isEmpty ||
            teams.any((team) => team.hasError))
          for (final entry in state.items)
            if (storeId == null || entry.storeId == storeId) entry,
      ],
      ownerId: isOwnerRole(ref.watch(currentRoleProvider))
          ? scope?.userId
          : null,
    );
    final canPickBranch =
        scope != null && scope.deviceStoreId == null && branches.length > 1;

    final notifier = ref.read(activityLogProvider.notifier);
    final loadingPeople = teams.any((team) => team.isLoading);
    final peopleError = teams.any((team) => team.hasError);

    Future<void> refresh() {
      for (final id in teamIds) {
        ref.invalidate(activityLogTeamProvider(id));
      }
      return notifier.refresh();
    }

    Future<void> openGroupSheet() async {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) => Consumer(
          builder: (sheetContext, sheetRef, _) {
            final currentState = sheetRef.watch(activityLogProvider);
            final currentNotifier = sheetRef.read(activityLogProvider.notifier);
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Kelompok aktivitas',
                          style: Theme.of(sheetContext).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (currentState.selectedGroups.isNotEmpty)
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () {
                            for (final group
                                in currentState.selectedGroups.toList()) {
                              currentNotifier.toggleGroupFilter(group);
                            }
                          },
                          child: const Text('Reset'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final group in ActivityFilterGroup.values) ...[
                            _GroupToggleButton(
                              group: group,
                              selected: currentState.selectedGroups.contains(
                                group,
                              ),
                              onTap: () =>
                                  currentNotifier.toggleGroupFilter(group),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    final branchSelect = AnchoredSelect<String?>(
      key: const ValueKey('activity-branch-filter'),
      label: 'Cabang',
      value: state.selectedStoreId,
      placeholder: 'Semua cabang',
      options: [
        const AnchoredSelectOption<String?>(
          value: null,
          label: 'Semua cabang',
        ),
        for (final branch in branches)
          AnchoredSelectOption<String?>(value: branch.id, label: branch.name),
      ],
      onChanged: notifier.setStoreFilter,
    );
    final actorSelect = AnchoredSelect<String?>(
      key: const ValueKey('activity-actor-filter'),
      label: 'Pelaku',
      value: state.selectedActorId,
      placeholder: 'Semua orang',
      enabled: !loadingPeople,
      options: [
        const AnchoredSelectOption<String?>(value: null, label: 'Semua orang'),
        for (final actor in actorOptions)
          AnchoredSelectOption<String?>(value: actor.id, label: actor.name),
      ],
      onChanged: notifier.setActorFilter,
    );
    final peopleStatus = loadingPeople
        ? 'Memuat anggota cabang…'
        : peopleError
        ? 'Daftar anggota belum lengkap. Muat ulang untuk mencoba lagi.'
        : null;

    final feedList = RefreshIndicator(
      onRefresh: refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (!context.isTablet)
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 12),
              sliver: SliverToBoxAdapter(
                child: _HpFilterBar(
                  canPickBranch: canPickBranch,
                  branchSelect: branchSelect,
                  actorSelect: actorSelect,
                  selectedGroupCount: state.selectedGroups.length,
                  onOpenGroups: openGroupSheet,
                  hasActiveFilters: state.hasActiveFilters,
                  onReset: notifier.resetFilters,
                  peopleStatus: peopleStatus,
                ),
              ),
            ),
          if (offline && state.items.isNotEmpty)
            const SliverPadding(
              padding: EdgeInsets.only(bottom: 8),
              sliver: SliverToBoxAdapter(child: _OfflineBanner()),
            ),
          ..._buildBodySlivers(
            context,
            state: state,
            offline: offline,
            disconnected: disconnected,
            notifier: notifier,
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );

    return AppPage(
      title: 'Log Aktivitas',
      subtitle: scope?.deviceStoreId != null
          ? 'Hanya cabang ini'
          : 'Semua cabang yang diizinkan',
      scrollable: false,
      actions: [
        SizedBox.square(
          dimension: 48,
          child: IconButton(
            tooltip: 'Muat ulang',
            onPressed: offline ? null : refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
      ],
      child: context.isTablet
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  key: const ValueKey('activity-tablet-filter-panel'),
                  width: 300,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: _TabletFilterSidebar(
                      canPickBranch: canPickBranch,
                      branchSelect: branchSelect,
                      actorSelect: actorSelect,
                      selectedGroups: state.selectedGroups,
                      onToggleGroup: notifier.toggleGroupFilter,
                      hasActiveFilters: state.hasActiveFilters,
                      onReset: notifier.resetFilters,
                      peopleStatus: peopleStatus,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(child: feedList),
              ],
            )
          : feedList,
    );
  }

  List<Widget> _buildBodySlivers(
    BuildContext context, {
    required ActivityLogState state,
    required bool offline,
    required bool disconnected,
    required ActivityLogNotifier notifier,
  }) {
    if (state.isLoading && state.items.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Memuat log aktivitas…'),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    if (state.items.isEmpty) {
      if (offline) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: _StatusState(
              icon: Icons.wifi_off_rounded,
              title: 'Tidak ada koneksi internet',
              subtitle: 'Sambungkan internet untuk melihat log aktivitas.',
              actionLabel: disconnected ? null : 'Coba lagi',
              onAction: disconnected ? null : notifier.refresh,
            ),
          ),
        ];
      }
      if (state.error != null) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: _StatusState(
              icon: Icons.error_outline_rounded,
              title: 'Log aktivitas gagal dimuat',
              subtitle: userMessage(state.error!),
              actionLabel: 'Coba lagi',
              onAction: notifier.refresh,
            ),
          ),
        ];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _StatusState(
            icon: Icons.history_rounded,
            title: state.hasActiveFilters
                ? 'Tidak ada aktivitas yang cocok'
                : 'Belum ada aktivitas',
            subtitle: state.hasActiveFilters
                ? 'Ubah atau reset filter untuk melihat catatan lainnya.'
                : 'Aktivitas cabang akan tercatat secara kronologis di sini.',
            actionLabel: state.hasActiveFilters ? 'Reset filter' : null,
            onAction: state.hasActiveFilters ? notifier.resetFilters : null,
          ),
        ),
      ];
    }

    final grouped = _groupByJakartaDay(state.items);
    return [
      for (final group in grouped) ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
          sliver: SliverToBoxAdapter(
            child: Text(
              group.label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        SliverList.separated(
          itemCount: group.entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) =>
              _ActivityLogRow(entry: group.entries[index]),
        ),
      ],
      if (state.loadMoreError != null)
        SliverPadding(
          padding: const EdgeInsets.only(top: 16),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: notifier.loadMore,
                child: const Text('Gagal memuat lanjutan. Coba lagi'),
              ),
            ),
          ),
        )
      else if (state.hasMore)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: state.isLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    )
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: notifier.loadMore,
                      child: const Text('Muat lebih banyak'),
                    ),
            ),
          ),
        ),
    ];
  }
}

typedef _ActorOption = ({String id, String name});

List<_ActorOption> _collectActors(
  List<TeamMember> teamMembers,
  List<ActivityLogEntry> entries, {
  required String? ownerId,
}) {
  final map = <String, String>{};
  for (final member in teamMembers) {
    final uid = member.userId;
    final name = member.name.trim();
    if (uid != null &&
        uid.isNotEmpty &&
        name.isNotEmpty &&
        !name.contains('@')) {
      map[uid] = name;
    }
  }
  for (final entry in entries) {
    final uid = entry.actorId;
    final name = entry.actorName?.trim() ?? '';
    if (uid != null &&
        uid.isNotEmpty &&
        name.isNotEmpty &&
        !name.contains('@')) {
      map.putIfAbsent(uid, () => name);
    }
  }
  if (ownerId != null) map.putIfAbsent(ownerId, () => 'Pemilik');
  final list = [for (final e in map.entries) (id: e.key, name: e.value)];
  list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
}

typedef _DayGroup = ({String label, List<ActivityLogEntry> entries});

List<_DayGroup> _groupByJakartaDay(List<ActivityLogEntry> entries) {
  final today = DateRange.startOfDay(DateRange.nowJakarta());
  final yesterday = today.subtract(const Duration(days: 1));
  final groups = <DateTime, List<ActivityLogEntry>>{};
  for (final entry in entries) {
    final day = DateRange.startOfDay(DateRange.toJakarta(entry.createdAt));
    groups.putIfAbsent(day, () => []).add(entry);
  }
  return [
    for (final entry in groups.entries)
      (
        label: DateRange.isSameDay(entry.key, today)
            ? 'Hari ini'
            : DateRange.isSameDay(entry.key, yesterday)
            ? 'Kemarin'
            : AppDateFormat.dateLongId.format(entry.key),
        entries: entry.value,
      ),
  ];
}

class _TabletFilterSidebar extends StatelessWidget {
  const _TabletFilterSidebar({
    required this.canPickBranch,
    required this.branchSelect,
    required this.actorSelect,
    required this.selectedGroups,
    required this.onToggleGroup,
    required this.hasActiveFilters,
    required this.onReset,
    this.peopleStatus,
  });

  final bool canPickBranch;
  final Widget branchSelect;
  final Widget actorSelect;
  final Set<ActivityFilterGroup> selectedGroups;
  final ValueChanged<ActivityFilterGroup> onToggleGroup;
  final bool hasActiveFilters;
  final VoidCallback onReset;
  final String? peopleStatus;

  @override
  Widget build(BuildContext context) {
    return Container(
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Text(
                'Filter',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: hasActiveFilters ? onReset : null,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Reset filter'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (canPickBranch) ...[
            branchSelect,
            const SizedBox(height: 12),
          ],
          actorSelect,
          if (peopleStatus case final status?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(status, style: Theme.of(context).textTheme.bodySmall),
            ),
          const Divider(height: 24, color: AppColors.border),
          const Text(
            'Kelompok aktivitas',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          for (final group in ActivityFilterGroup.values) ...[
            _GroupToggleButton(
              group: group,
              selected: selectedGroups.contains(group),
              onTap: () => onToggleGroup(group),
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _HpFilterBar extends StatelessWidget {
  const _HpFilterBar({
    required this.canPickBranch,
    required this.branchSelect,
    required this.actorSelect,
    required this.selectedGroupCount,
    required this.onOpenGroups,
    required this.hasActiveFilters,
    required this.onReset,
    this.peopleStatus,
  });

  final bool canPickBranch;
  final Widget branchSelect;
  final Widget actorSelect;
  final int selectedGroupCount;
  final VoidCallback onOpenGroups;
  final bool hasActiveFilters;
  final VoidCallback onReset;
  final String? peopleStatus;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Container(
      padding: const EdgeInsets.all(12),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canPickBranch && scale < 1.5)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: branchSelect),
                const SizedBox(width: 8),
                Expanded(child: actorSelect),
              ],
            )
          else ...[
            if (canPickBranch) ...[
              branchSelect,
              const SizedBox(height: 10),
            ],
            actorSelect,
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('activity-group-sheet-button'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onOpenGroups,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(
                  selectedGroupCount == 0
                      ? 'Kelompok'
                      : 'Kelompok ($selectedGroupCount)',
                ),
              ),
              if (hasActiveFilters)
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: onReset,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                  label: const Text('Reset filter'),
                ),
            ],
          ),
          if (peopleStatus case final status?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(status, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

class _GroupToggleButton extends StatelessWidget {
  const _GroupToggleButton({
    required this.group,
    required this.selected,
    required this.onTap,
  });

  final ActivityFilterGroup group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.accentSurface : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.accent : AppColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    size: 20,
                    color: selected
                        ? AppColors.accent
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      group.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityLogRow extends StatelessWidget {
  const _ActivityLogRow({required this.entry});

  final ActivityLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activity = describeActivity(entry);
    final defaultPin = entry.usesDefaultPin;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.accentSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(
                _groupIcon(entry.group),
                size: 20,
                color: AppColors.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity.sentence,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (activity.detail case final detail?) ...[
                  const SizedBox(height: 6),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (defaultPin) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningSurface,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'PIN bawaan',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.onWarningSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _groupIcon(ActivityFilterGroup group) {
    return switch (group) {
      ActivityFilterGroup.cashierAndDrawer => Icons.point_of_sale_outlined,
      ActivityFilterGroup.employeesAndPin => Icons.badge_outlined,
      ActivityFilterGroup.devicesAndPairing => Icons.devices_outlined,
      ActivityFilterGroup.productsAndStock => Icons.inventory_2_outlined,
      ActivityFilterGroup.settingsAndBranches =>
        Icons.store_mall_directory_outlined,
      ActivityFilterGroup.other => Icons.history_rounded,
    };
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 18,
            color: AppColors.onWarningSurface,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Offline. Menampilkan data terakhir.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.onWarningSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusState extends StatelessWidget {
  const _StatusState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
