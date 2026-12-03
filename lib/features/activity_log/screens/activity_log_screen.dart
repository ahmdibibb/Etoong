import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/employees/models/team_member.dart';
import '../../../models/branch.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';
import '../models/activity_log_entry.dart';
import '../providers/activity_log_provider.dart';

class ActivityLogScreen extends ConsumerWidget {
  const ActivityLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canProvider(Perm.reportsView))) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: const SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Anda tidak memiliki izin untuk melihat log aktivitas.',
                textAlign: TextAlign.center,
              ),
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
    final selectedBranchName = state.selectedStoreId == null
        ? 'Semua cabang'
        : branches
                  .where((b) => b.id == state.selectedStoreId)
                  .firstOrNull
                  ?.name ??
              'Cabang terpilih';
    final selectedActorName = state.selectedActorId == null
        ? 'Semua orang'
        : actorOptions
                  .where((a) => a.id == state.selectedActorId)
                  .firstOrNull
                  ?.name ??
              'Karyawan terpilih';

    final notifier = ref.read(activityLogProvider.notifier);
    final loadingPeople = teams.any((team) => team.isLoading);
    final peopleError = teams.any((team) => team.hasError);

    Future<void> refresh() {
      for (final id in teamIds) {
        ref.invalidate(activityLogTeamProvider(id));
      }
      return notifier.refresh();
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: RefreshIndicator(
              onRefresh: refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    sliver: SliverToBoxAdapter(
                      child: _Header(
                        scopeLabel: scope?.deviceStoreId != null
                            ? 'Hanya cabang ini'
                            : 'Semua cabang yang diizinkan',
                        onRefresh: offline ? null : refresh,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    sliver: SliverToBoxAdapter(
                      child: _FilterPanel(
                        canPickBranch: canPickBranch,
                        branchLabel: selectedBranchName,
                        onPickBranch: canPickBranch
                            ? () => _showBranchSheet(
                                context,
                                branches,
                                state.selectedStoreId,
                                notifier.setStoreFilter,
                              )
                            : null,
                        actorLabel: selectedActorName,
                        onPickActor: loadingPeople
                            ? null
                            : () => _showActorSheet(
                                context,
                                actorOptions,
                                state.selectedActorId,
                                notifier.setActorFilter,
                              ),
                        selectedGroups: state.selectedGroups,
                        onToggleGroup: notifier.toggleGroupFilter,
                        hasActiveFilters: state.hasActiveFilters,
                        onReset: notifier.resetFilters,
                        peopleStatus: loadingPeople
                            ? 'Memuat anggota cabang…'
                            : peopleError
                            ? 'Daftar anggota belum lengkap. Muat ulang untuk mencoba lagi.'
                            : null,
                      ),
                    ),
                  ),
                  if (offline && state.items.isNotEmpty)
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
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
            ),
          ),
        ),
      ),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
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
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: group.entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                _ActivityLogRow(entry: group.entries[index]),
          ),
        ),
      ],
      if (state.loadMoreError != null)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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

  Future<void> _showBranchSheet(
    BuildContext context,
    List<Branch> branches,
    String? currentStoreId,
    ValueChanged<String?> onSelect,
  ) {
    return showAdaptiveSheet<void>(
      context: context,
      builder: (sheetContext) => _SelectionSheet(
        title: 'Pilih cabang',
        options: [
          (id: null, label: 'Semua cabang'),
          for (final branch in branches) (id: branch.id, label: branch.name),
        ],
        selectedId: currentStoreId,
        onSelect: (id) {
          Navigator.of(sheetContext).pop();
          onSelect(id);
        },
      ),
    );
  }

  Future<void> _showActorSheet(
    BuildContext context,
    List<_ActorOption> actors,
    String? currentActorId,
    ValueChanged<String?> onSelect,
  ) {
    return showAdaptiveSheet<void>(
      context: context,
      builder: (sheetContext) => _SelectionSheet(
        title: 'Pilih pelaku',
        options: [
          (id: null, label: 'Semua orang'),
          for (final actor in actors) (id: actor.id, label: actor.name),
        ],
        selectedId: currentActorId,
        onSelect: (id) {
          Navigator.of(sheetContext).pop();
          onSelect(id);
        },
      ),
    );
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

class _Header extends StatelessWidget {
  const _Header({required this.scopeLabel, required this.onRefresh});

  final String scopeLabel;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!context.isTablet) ...[
          const AppHamburgerButton(size: 48),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Log Aktivitas', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 2),
              Text(
                scopeLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        SizedBox.square(
          dimension: 48,
          child: IconButton(
            tooltip: 'Muat ulang',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
      ],
    );
  }
}

class _FilterPanel extends StatelessWidget {
  const _FilterPanel({
    required this.canPickBranch,
    required this.branchLabel,
    required this.onPickBranch,
    required this.actorLabel,
    required this.onPickActor,
    required this.selectedGroups,
    required this.onToggleGroup,
    required this.hasActiveFilters,
    required this.onReset,
    this.peopleStatus,
  });

  final bool canPickBranch;
  final String branchLabel;
  final VoidCallback? onPickBranch;
  final String actorLabel;
  final VoidCallback? onPickActor;
  final Set<ActivityFilterGroup> selectedGroups;
  final ValueChanged<ActivityFilterGroup> onToggleGroup;
  final bool hasActiveFilters;
  final VoidCallback onReset;
  final String? peopleStatus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (canPickBranch)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onPickBranch,
                  icon: const Icon(Icons.store_outlined, size: 18),
                  label: Text(branchLabel),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: onPickActor,
                icon: const Icon(Icons.person_outline_rounded, size: 18),
                label: Text(actorLabel),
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final group in ActivityFilterGroup.values)
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  child: FilterChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(group.label),
                    selected: selectedGroups.contains(group),
                    onSelected: (_) => onToggleGroup(group),
                  ),
                ),
            ],
          ),
        ],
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
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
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
                color: AppColors.accentContainer,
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
                        color: AppColors.warningOn,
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
            color: AppColors.warningOn,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Offline. Menampilkan data terakhir.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.warningOn,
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

class _SelectionSheet extends StatelessWidget {
  const _SelectionSheet({
    required this.title,
    required this.options,
    required this.selectedId,
    required this.onSelect,
  });

  final String title;
  final List<({String? id, String label})> options;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final option = options[index];
                    final selected = option.id == selectedId;
                    return ListTile(
                      minTileHeight: 48,
                      title: Text(option.label),
                      trailing: selected
                          ? const Icon(
                              Icons.check_rounded,
                              color: AppColors.accent,
                            )
                          : null,
                      onTap: () => onSelect(option.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
