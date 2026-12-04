import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../../screens/reports/widgets/report_filter_sheet.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_page.dart';
import '../../../widgets/sheet_surface.dart';
import '../../devices/providers/device_providers.dart';
import '../models/team_member.dart';
import '../providers/team_providers.dart';
import '../widgets/pin_pad_sheet.dart';
import '../widgets/team_member_form.dart';
import '../widgets/team_member_tile.dart';

class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canManage = canWidget(ref, Perm.staffManage);
    return AppPage(
      title: 'Karyawan',
      embedded: embedded,
      scrollable: false,
      actions: [
        if (canManage)
          FilledButton.icon(
            key: const Key('team-add'),
            onPressed: () => _openAdd(context, ref),
            icon: const Icon(Icons.person_add, size: 18),
            label: const Text('Tambah Karyawan'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
      ],
      child: canManage
          ? const _TeamBody()
          : const _Message(
              icon: Icons.lock_outline,
              text:
                  'Akses ditolak. Hanya Owner atau Manajer yang dapat '
                  'mengelola karyawan.',
            ),
    );
  }

  Future<void> _openAdd(BuildContext context, WidgetRef ref) async {
    final actorRole = ref.read(currentRoleProvider);
    final inPusat =
        ref.read(effectiveWorkspaceProvider) == OwnerWorkspace.pusat;
    final settings = ref.read(settingsProvider);
    final initialStoreId = inPusat ? null : settings.storeId;
    final values = await showAdaptiveSheet<TeamMemberFormValues>(
      context: context,
      builder: (_) => Consumer(
        builder: (context, sheetRef, _) {
          final branches = sheetRef.watch(branchesProvider).value ?? const [];
          return TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: {
              ?initialStoreId: settings.storeName.trim().isEmpty
                  ? 'Outlet aktif'
                  : settings.storeName,
              for (final branch in branches)
                if (branch.isActive &&
                    (isOwnerRole(actorRole) || branch.id == initialStoreId))
                  branch.id: branch.name,
            },
            initialStoreId: initialStoreId,
            actorRole: actorRole,
            onSubmit: (values) => ref
                .read(teamListProvider.notifier)
                .createEmployee(
                  storeId: values.storeId!,
                  employeeId: values.employeeId,
                  fullName: values.name,
                  role: values.role,
                  initialPin: values.initialPin,
                  actorPin: values.actorPin!,
                  branchIds: values.branchIds,
                  position: values.position,
                  phone: values.phone,
                  employeeNumber: values.employeeNumber,
                  contactEmail: values.contactEmail,
                ),
          );
        },
      ),
    );
    if (values == null || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Karyawan ditambahkan')));
  }

  static Map<String, String> _branchMap(WidgetRef ref) {
    final branches = ref.read(branchesProvider).value ?? const <Branch>[];
    return {
      for (final branch in branches)
        if (branch.isActive) branch.id: branch.name,
    };
  }
}

class _TeamBody extends ConsumerStatefulWidget {
  const _TeamBody();

  @override
  ConsumerState<_TeamBody> createState() => _TeamBodyState();
}

class _TeamBodyState extends ConsumerState<_TeamBody> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(filteredTeamProvider);
    final filter = ref.watch(teamStatusFilterProvider);
    final actorRole = ref.watch(currentRoleProvider);
    final actorId = ref.watch(currentUserIdProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final inPusat =
        isOwnerRole(actorRole) &&
        resolveEffectiveWorkspace(
              role: actorRole,
              cashierMode: cashierMode,
              readWorkspace: () => ref.watch(workspaceProvider),
            ) ==
            OwnerWorkspace.pusat;
    final offline = ref.watch(isOfflineProvider);
    final branches = inPusat
        ? (ref.watch(branchesProvider).value ?? const <Branch>[])
        : const <Branch>[];
    final activeBranches = branches.where((b) => b.isActive).toList();
    final managedBranches = activeBranches.where((b) => b.canManage).toList();
    final outletBranches = managedBranches.isNotEmpty
        ? managedBranches
        : activeBranches;
    final managedBranchIds = {for (final b in outletBranches) b.id};
    final selectedOutlet = inPusat ? ref.watch(teamOutletFilterProvider) : null;
    final activeStoreId = ref.watch(
      settingsProvider.select((state) => state.storeId),
    );
    final selectedOutletName = selectedOutlet == null
        ? 'Semua outlet'
        : outletBranches
                  .where((b) => b.id == selectedOutlet)
                  .firstOrNull
                  ?.name ??
              'Semua outlet';
    final hasOutletFilter = inPusat && outletBranches.isNotEmpty;
    final isTablet = context.isTablet;
    final stackFilters =
        context.screenWidth < 420 ||
        MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;

    final outletField = ReportOutletField(
      key: const Key('team-outlet-filter'),
      storeId: selectedOutlet,
      activeName: selectedOutletName,
      outlets: [
        for (final branch in outletBranches)
          ReportFilterOption(id: branch.id, label: branch.name),
      ],
      onChanged: (value) =>
          ref.read(teamOutletFilterProvider.notifier).select(value),
    );
    final searchField = TextField(
      key: const Key('team-search-input'),
      controller: _searchController,
      onChanged: (value) => setState(() => _query = value),
      decoration: InputDecoration(
        labelText: 'Cari nama',
        hintText: 'Cari nama karyawan…',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _query.isNotEmpty
            ? IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'Hapus pencarian',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                icon: const Icon(Icons.close_rounded, size: 18),
              )
            : null,
      ),
    );

    final normalizedQuery = _query.trim().toLowerCase();

    final filterSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offline)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warningSurface,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
            child: const Text(
              'Sambungkan internet untuk menambah atau mengubah data karyawan.',
              style: TextStyle(
                color: AppColors.onWarningSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (hasOutletFilter && !stackFilters)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (isTablet)
                SizedBox(width: 240, child: outletField)
              else
                Expanded(child: outletField),
              const SizedBox(width: 12),
              Expanded(child: searchField),
            ],
          )
        else ...[
          if (hasOutletFilter) ...[outletField, const SizedBox(height: 10)],
          searchField,
        ],
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in TeamStatusFilter.values) ...[
                if (item != TeamStatusFilter.values.first)
                  const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  child: ChoiceChip(
                    key: Key('team-filter-${item.name}'),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    showCheckmark: true,
                    label: Text(item.label),
                    selected: filter == item,
                    onSelected: (_) => ref
                        .read(teamStatusFilterProvider.notifier)
                        .select(item),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    return RefreshIndicator(
      onRefresh: () => ref.read(teamListProvider.notifier).refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ...members.when(
            loading: () => [
              SliverToBoxAdapter(child: filterSection),
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(
                    key: Key('team-loading'),
                    semanticsLabel: 'Memuat daftar karyawan',
                  ),
                ),
              ),
            ],
            error: (error, _) => [
              SliverToBoxAdapter(child: filterSection),
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Message(
                  icon: Icons.error_outline,
                  text: _cleanError(error),
                  onRetry: () => ref.read(teamListProvider.notifier).refresh(),
                ),
              ),
            ],
            data: (list) {
              final visibleList = normalizedQuery.isEmpty
                  ? list
                  : [
                      for (final member in list)
                        if (member.name.toLowerCase().contains(normalizedQuery))
                          member,
                    ];

              if (visibleList.isEmpty) {
                return [
                  SliverToBoxAdapter(child: filterSection),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Message(
                      icon: Icons.people_outline,
                      text: normalizedQuery.isNotEmpty
                          ? 'Tidak ada karyawan bernama "${_query.trim()}".'
                          : filter == TeamStatusFilter.all
                          ? (selectedOutlet != null
                                ? 'Belum ada karyawan di outlet ini.'
                                : 'Belum ada karyawan di toko ini.')
                          : 'Tidak ada karyawan dengan status ${filter.label}.',
                      actionLabel: normalizedQuery.isNotEmpty
                          ? 'Reset pencarian'
                          : null,
                      onRetry: normalizedQuery.isNotEmpty
                          ? () {
                              _searchController.clear();
                              setState(() => _query = '');
                            }
                          : () => ref.read(teamListProvider.notifier).refresh(),
                    ),
                  ),
                ];
              }
              final branchNames = {
                for (final branch in branches) branch.id: branch.name,
              };
              final groups = <String?, List<TeamMember>>{};
              for (final member in visibleList) {
                (groups[inPusat ? member.homeStoreId : null] ??= []).add(
                  member,
                );
              }
              final groupIds = [
                if (inPusat)
                  for (final branch in branches)
                    if (groups.containsKey(branch.id)) branch.id,
                ...groups.keys.where((id) => !branchNames.containsKey(id)),
              ];
              return [
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 24),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        filterSection,
                        const SizedBox(height: 12),
                        for (final id in groupIds) ...[
                          if (inPusat)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  branchNames[id] ??
                                      'Outlet asal belum tercatat',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                            ),
                          AppResponsiveGrid(
                            minTileWidth: isTablet ? 280 : 260,
                            spacing: 12,
                            maxColumns: isTablet ? 3 : 1,
                            children: [
                              for (final member in groups[id]!)
                                _buildTile(
                                  context,
                                  ref: ref,
                                  member: member,
                                  actorRole: actorRole,
                                  actorId: actorId,
                                  inPusat: inPusat,
                                  activeStoreId: activeStoreId,
                                  managedBranchIds: managedBranchIds,
                                  branchNames: branchNames,
                                ),
                            ],
                          ),
                          if (inPusat) const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ),
              ];
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required WidgetRef ref,
    required TeamMember member,
    required String actorRole,
    required String? actorId,
    required bool inPusat,
    required String? activeStoreId,
    required Set<String> managedBranchIds,
    required Map<String, String> branchNames,
  }) {
    final canManageTarget =
        member.role != 'owner' &&
        (actorRole != 'manager' || member.role != 'manager');
    final canEditProfile =
        member.employeeId != null &&
        (member.homeStoreId == null ||
            member.homeStoreId == activeStoreId ||
            (inPusat && managedBranchIds.contains(member.homeStoreId))) &&
        canManageTarget &&
        (member.userId == null ||
            (member.userId != actorId && member.isInternal)) &&
        (actorRole == StoreRole.owner ||
            (actorRole == StoreRole.manager &&
                member.userId != null &&
                const {
                  StoreRole.cashier,
                  StoreRole.warehouse,
                  StoreRole.staff,
                }.contains(member.role)));
    return TeamMemberTile(
      key: ValueKey(member.employeeId ?? member.name),
      member: member,
      branchNames: branchNames,
      viewingStoreId: inPusat ? null : activeStoreId,
      canManage: canManageTarget,
      onLink: () => _openLink(context, ref, member),
      onEditProfile: canEditProfile
          ? () => _editProfile(
              context,
              ref.read(teamListProvider.notifier),
              member,
            )
          : null,
      onEditAccess: () => _editAccess(context, ref, member, actorRole),
      onResetPin: () => _resetPin(context, ref, member),
      onToggleActive: () => _toggleActive(context, ref, member),
    );
  }

  Future<void> _editProfile(
    BuildContext context,
    TeamListNotifier team,
    TeamMember member,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final values = await showAdaptiveSheet<TeamMemberFormValues>(
      context: context,
      builder: (_) => TeamMemberForm.edit(
        member: member,
        onSubmit: (values) => team.updateProfile(
          employeeId: values.employeeId,
          position: values.position,
          phone: values.phone,
          employeeNumber: values.employeeNumber,
          contactEmail: values.contactEmail,
          storeId: member.homeStoreId,
        ),
      ),
    );
    if (values == null || !messenger.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Data karyawan disimpan')),
    );
  }

  Future<void> _openLink(
    BuildContext context,
    WidgetRef ref,
    TeamMember member,
  ) async {
    final employeeId = member.employeeId;
    if (employeeId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final values = await showAdaptiveSheet<TeamMemberFormValues>(
      context: context,
      builder: (_) => TeamMemberForm(
        title: 'Buat Akun untuk ${member.name}',
        submitLabel: 'Buat Akun',
        branches: const {},
        actorRole: '',
        lockedName: member.name,
        withAccessFields: false,
        onSubmit: (values) => ref
            .read(teamListProvider.notifier)
            .linkEmployee(
              employeeId: employeeId,
              initialPin: values.initialPin,
              actorPin: values.actorPin!,
            ),
      ),
    );
    if (values == null || !messenger.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Akun karyawan dibuat')),
    );
  }

  Future<void> _resetPin(
    BuildContext context,
    WidgetRef ref,
    TeamMember member,
  ) async {
    final employeeId = member.employeeId;
    if (employeeId == null) return;
    final useDefaultPin = await showAdaptiveSheet<bool>(
      context: context,
      builder: (context) => SheetSurface(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Reset PIN', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppTheme.spacingSm),
              Text('${member.name} wajib mengganti PIN saat masuk berikutnya.'),
              const SizedBox(height: AppTheme.spacingMd),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Kembalikan ke 123456'),
              ),
              const SizedBox(height: AppTheme.spacingSm),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Pakai PIN lain'),
              ),
            ],
          ),
        ),
      ),
    );
    if (useDefaultPin == null || !context.mounted) return;
    final String? newPin;
    if (useDefaultPin) {
      newPin = null;
    } else {
      newPin = await showPinPadSheet(
        context: context,
        title: 'PIN baru untuk ${member.name}',
      );
      if (newPin == null || !context.mounted) return;
    }
    final actorPin = await showPinPadSheet(
      context: context,
      title: 'PIN Anda',
      subtitle: 'Konfirmasi reset PIN',
      submitOnComplete: true,
    );
    if (actorPin == null || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(teamListProvider.notifier)
          .resetPin(
            employeeId: employeeId,
            userId: member.userId,
            newPin: newPin,
            actorPin: actorPin,
          ),
      success: newPin == null
          ? 'PIN ${member.name} sekarang 123456'
          : 'PIN ${member.name} sudah diganti',
    );
  }

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    TeamMember member,
  ) async {
    final employeeId = member.employeeId;
    if (employeeId == null) return;
    if (member.isActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Nonaktifkan karyawan?'),
          content: Text(
            '${member.name} tidak dapat absen atau masuk sampai diaktifkan lagi.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              key: const Key('confirm-deactivate'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Nonaktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await _run(
      context,
      () => ref
          .read(teamListProvider.notifier)
          .setActive(employeeId: employeeId, active: !member.isActive),
    );
  }

  Future<void> _editAccess(
    BuildContext context,
    WidgetRef ref,
    TeamMember member,
    String actorRole,
  ) async {
    final employeeId = member.employeeId;
    if (employeeId == null) return;
    final branches = TeamScreen._branchMap(ref);
    final values = await showDialog<_AccessValues>(
      context: context,
      builder: (context) => _AccessDialog(
        member: member,
        branches: branches,
        actorRole: actorRole,
      ),
    );
    if (values == null || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(teamListProvider.notifier)
          .updateAccess(
            employeeId: employeeId,
            role: values.role,
            branchIds: values.branchIds,
            storeId: member.homeStoreId,
          ),
    );
  }
}

class _AccessValues {
  const _AccessValues(this.role, this.branchIds);

  final String role;
  final List<String> branchIds;
}

class _AccessDialog extends StatefulWidget {
  const _AccessDialog({
    required this.member,
    required this.branches,
    required this.actorRole,
  });

  final TeamMember member;
  final Map<String, String> branches;
  final String actorRole;

  @override
  State<_AccessDialog> createState() => _AccessDialogState();
}

class _AccessDialogState extends State<_AccessDialog> {
  late final List<MapEntry<String, String>> _roles = teamRoleLabels.entries
      .where((entry) => entry.key != 'owner' && entry.key != 'staff')
      .where(
        (entry) =>
            widget.actorRole != 'manager' ||
            (entry.key != 'manager' && widget.member.role != 'manager'),
      )
      .toList();

  late String _role = _roles.any((e) => e.key == widget.member.role)
      ? widget.member.role
      : (_roles.isNotEmpty ? _roles.first.key : 'cashier');
  late final Set<String> _branchIds = {...widget.member.branchIds};

  @override
  Widget build(BuildContext context) {
    final isLegacyStaff = widget.member.role == 'staff';
    return AlertDialog(
      title: Text('Peran & cabang ${widget.member.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isLegacyStaff) ...[
              const Text(
                'Peran Staf tidak dipakai lagi. Pilih peran pengganti untuk karyawan ini.',
                style: TextStyle(fontSize: 12, color: AppColors.onWarningSurface),
              ),
              const SizedBox(height: AppTheme.spacingSm),
            ],
            DropdownButtonFormField<String>(
              key: const Key('access-role'),
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Peran'),
              items: _roles
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _role = value ?? _role),
            ),
            const SizedBox(height: AppTheme.spacingMd),
            Wrap(
              spacing: AppTheme.spacingSm,
              runSpacing: AppTheme.spacingSm,
              children: widget.branches.entries
                  .map(
                    (entry) => FilterChip(
                      key: Key('access-branch-${entry.key}'),
                      label: Text(entry.value),
                      selected: _branchIds.contains(entry.key),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _branchIds.add(entry.key);
                        } else {
                          _branchIds.remove(entry.key);
                        }
                      }),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            const Text(
              'Satu PIN berlaku di semua cabang yang dipilih.',
              key: Key('access-branch-helper'),
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('access-submit'),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () =>
              Navigator.pop(context, _AccessValues(_role, _branchIds.toList())),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

Future<void> _run(
  BuildContext context,
  Future<void> Function() action, {
  String success = 'Berhasil disimpan',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(success)));
    }
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(_cleanError(error))));
    }
  }
}

String _cleanError(Object error) => userMessage(error);

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    this.onRetry,
    this.actionLabel,
  });

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: AppTheme.spacingSm),
            Text(text, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: AppTheme.spacingMd),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: onRetry,
                child: Text(actionLabel ?? 'Muat ulang'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
