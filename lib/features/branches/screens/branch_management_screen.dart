import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';
import '../../../widgets/startup_status.dart';
import '../../devices/providers/device_providers.dart';
import '../../employees/providers/team_providers.dart';
import '../../employees/services/employee_service.dart';
import '../controllers/branch_create_wizard_controller.dart';
import '../widgets/branch_form_dialog.dart';
import 'branch_create_wizard_screen.dart';

class BranchManagementScreen extends ConsumerStatefulWidget {
  const BranchManagementScreen({super.key});

  @override
  ConsumerState<BranchManagementScreen> createState() =>
      _BranchManagementScreenState();
}

class _BranchManagementScreenState
    extends ConsumerState<BranchManagementScreen> {
  String? _switchingBranchId;
  String? _togglingBranchId;
  bool _wizardOpen = false;

  bool get _busy =>
      _wizardOpen || _switchingBranchId != null || _togglingBranchId != null;

  @override
  Widget build(BuildContext context) {
    final branchesAsync = ref.watch(branchesProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final role = ref.watch(currentRoleProvider);
    final isOwner = isOwnerRole(role);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final inPusat = isOwner && workspace == OwnerWorkspace.pusat;
    final viewAsync = inPusat
        ? _mergePusatBranches(
            ref.watch(organizationBranchesProvider),
            branchesAsync,
          )
        : branchesAsync;
    final offline = ref.watch(isOfflineProvider);
    final tokenReadFailed = ref.watch(deviceTokenProvider).hasError;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.only(top: 16, bottom: 20),
                    sliver: SliverToBoxAdapter(
                      child: _ScreenHeader(inPusat: inPusat),
                    ),
                  ),
                  if (cashierMode != false && !isOwner)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: cashierMode == true
                          ? const Center(
                              child: Text(
                                'Kelola cabang dari perangkat yang tidak dihubungkan.',
                              ),
                            )
                          : StartupStatus(
                              message: tokenReadFailed
                                  ? 'Status perangkat belum dapat dibaca.'
                                  : 'Memeriksa status perangkat…',
                              onRetry: tokenReadFailed
                                  ? () => ref.invalidate(deviceTokenProvider)
                                  : null,
                            ),
                    )
                  else
                    viewAsync.when(
                      loading: () => const SliverFillRemaining(
                        hasScrollBody: false,
                        child: _LoadingState(),
                      ),
                      error: (_, _) => SliverFillRemaining(
                        hasScrollBody: false,
                        child: _ErrorState(
                          onRetry: () {
                            if (inPusat) {
                              ref.invalidate(organizationBranchesProvider);
                            }
                            ref.read(branchesProvider.notifier).refresh();
                          },
                        ),
                      ),
                      data: (branches) {
                        if (branches.isEmpty) {
                          return const SliverFillRemaining(
                            hasScrollBody: false,
                            child: _EmptyState(),
                          );
                        }
                        return SliverToBoxAdapter(
                          child: _BranchContent(
                            branches: branches,
                            inPusat: inPusat,
                            offline: offline,
                            switchingBranchId: _switchingBranchId,
                            togglingBranchId: _togglingBranchId,
                            onCreate: (active) =>
                                _showBranchWizard(active, branches),
                            onEdit: _showBranchForm,
                            onSwitch: _switchBranch,
                            onToggleActive: _toggleBranchActive,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _switchBranch(Branch branch) async {
    if (_busy) return;
    setState(() => _switchingBranchId = branch.id);
    final error = await ref
        .read(branchesProvider.notifier)
        .switchBranch(branch.id);
    if (!mounted) return;
    setState(() => _switchingBranchId = null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(error ?? 'Cabang aktif diganti ke ${branch.name}'),
          backgroundColor: error == null
              ? AppColors.textPrimary
              : AppColors.error,
        ),
      );
  }

  Future<void> _toggleBranchActive(Branch branch) async {
    if (_busy) return;
    if (ref.read(isOfflineProvider)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Sambungkan internet untuk mengubah status cabang.'),
          ),
        );
      return;
    }

    if (branch.isActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text('Nonaktifkan ${branch.name}?'),
          content: const Text(
            'Riwayat transaksi, kasir, dan laporan outlet ini tetap tersimpan. '
            'Selama nonaktif, perangkat di outlet ini tidak dapat dipakai '
            'berjualan sampai outlet diaktifkan kembali.',
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Nonaktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final nextActive = !branch.isActive;
    setState(() => _togglingBranchId = branch.id);
    final error = await ref
        .read(branchesProvider.notifier)
        .setBranchActive(branchId: branch.id, isActive: nextActive);
    if (!mounted) return;
    if (error == null) ref.invalidate(organizationBranchesProvider);
    setState(() => _togglingBranchId = null);
    final displayError = error != null ? branchStatusErrorMessage(error) : null;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            displayError ??
                (nextActive
                    ? '${branch.name} diaktifkan.'
                    : '${branch.name} dinonaktifkan.'),
          ),
          backgroundColor: displayError == null
              ? AppColors.textPrimary
              : AppColors.error,
        ),
      );
  }

  Future<void> _showBranchWizard(Branch active, List<Branch> branches) async {
    if (_busy) return;
    final userId = ref.read(currentUserIdProvider);
    final epoch = ref.read(authEpochProvider);
    bool sameSession() =>
        mounted &&
        _switchingBranchId == null &&
        _togglingBranchId == null &&
        ref.read(currentUserIdProvider) == userId &&
        ref.read(authEpochProvider) == epoch;

    void checkSession() {
      if (!sameSession()) throw StateError('Branch wizard session changed');
    }

    final notifier = ref.read(branchesProvider.notifier);
    final controller = BranchCreateWizardController(
      activeBranch: active,
      initialBranches: branches,
      inventoryEnabled: active.inventoryEnabled,
      taxEnabled: active.taxEnabled ?? false,
      taxRate: active.taxRate ?? 0,
      createBranch: (draft) {
        checkSession();
        return notifier.createBranch(
          name: draft.name.trim(),
          address: _optional(draft.address),
          phone: _optional(draft.phone),
          businessType: draft.businessType,
          inventoryEnabled: draft.inventoryEnabled,
          province: draft.province?.name,
          city: draft.city?.name,
          taxEnabled: draft.taxEnabled,
          taxRate: draft.taxRate,
        );
      },
      loadBranches: () {
        checkSession();
        return notifier.reloadForBranchWizard();
      },
      copyCatalog: (from, to) {
        checkSession();
        return ref.read(branchServiceProvider).copyCatalog(from, to);
      },
      loadTeam: (storeId) {
        checkSession();
        return ref
            .read(employeeServiceProvider)
            .listTeam(storeId)
            .timeout(const Duration(seconds: 30));
      },
      updateAccess:
          ({
            required storeId,
            required employeeId,
            required role,
            required branchIds,
          }) async {
            checkSession();
            await ref
                .read(employeeServiceProvider)
                .updateAccess(
                  storeId: storeId,
                  employeeId: employeeId,
                  role: role,
                  branchIds: branchIds,
                )
                .timeout(const Duration(seconds: 30));
            if (sameSession()) {
              ref.invalidate(teamListProvider);
              ref.invalidate(deviceRosterProvider);
            }
          },
    );
    _wizardOpen = true;
    final String? pairingBranch;
    try {
      pairingBranch = await showBranchCreateWizard(context, controller);
    } finally {
      _wizardOpen = false;
      controller.dispose();
    }
    final createdId = controller.branchId;
    if (!mounted || !sameSession() || createdId == null) return;
    final listed = ref
        .read(branchesProvider)
        .value
        ?.any((branch) => branch.id == createdId);
    if (listed != true) ref.invalidate(branchesProvider);
    if (pairingBranch == null) return;
    context.push(
      Uri(
        path: '/settings/perangkat',
        queryParameters: {'pairingBranch': pairingBranch},
      ).toString(),
    );
  }

  String? _optional(String value) => value.trim().isEmpty ? null : value.trim();

  static AsyncValue<List<Branch>> _mergePusatBranches(
    AsyncValue<List<Branch>> orgAsync,
    AsyncValue<List<Branch>> authAsync,
  ) {
    return orgAsync.whenData((orgList) {
      final authList = authAsync.value ?? const <Branch>[];
      final authById = {for (final b in authList) b.id: b};
      final orgId = authList.firstOrNull?.organizationId;
      final orgName = authList.firstOrNull?.organizationName ?? '';
      final merged = [
        for (final branch in orgList)
          authById[branch.id] == null
              ? branch.copyWith(
                  organizationId: branch.organizationId ?? orgId,
                  organizationName: branch.organizationName.isEmpty
                      ? orgName
                      : branch.organizationName,
                )
              : branch.copyWith(
                  organizationId: authById[branch.id]!.organizationId,
                  organizationName: authById[branch.id]!.organizationName,
                  inventoryEnabled: authById[branch.id]!.inventoryEnabled,
                  isCurrent: authById[branch.id]!.isCurrent,
                  taxEnabled: authById[branch.id]!.taxEnabled,
                  taxRate: authById[branch.id]!.taxRate,
                ),
      ];
      merged.sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return 0;
      });
      return merged;
    });
  }

  Future<void> _showBranchForm(Branch branch) async {
    await showDialog<void>(
      context: context,
      builder: (context) => BranchFormDialog(
        branch: branch,
        onSubmit:
            ({
              required name,
              address,
              phone,
              required businessType,
              required inventoryEnabled,
            }) {
              final notifier = ref.read(branchesProvider.notifier);
              return notifier.updateBranch(
                branchId: branch.id,
                name: name,
                address: address,
                phone: phone,
                businessType: businessType,
                inventoryEnabled: inventoryEnabled,
              );
            },
      ),
    );
  }
}

class _ScreenHeader extends StatelessWidget {
  const _ScreenHeader({required this.inPusat});

  final bool inPusat;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!context.isTablet) ...[
          const AppHamburgerButton(size: 48),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cabang', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                inPusat
                    ? 'Buat, ubah, atau nonaktifkan outlet organisasi.'
                    : 'Pilih lokasi kerja aktif dan kelola profil cabang organisasi.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BranchContent extends StatelessWidget {
  const _BranchContent({
    required this.branches,
    required this.inPusat,
    required this.offline,
    required this.switchingBranchId,
    required this.togglingBranchId,
    required this.onCreate,
    required this.onEdit,
    required this.onSwitch,
    required this.onToggleActive,
  });

  final List<Branch> branches;
  final bool inPusat;
  final bool offline;
  final String? switchingBranchId;
  final String? togglingBranchId;
  final ValueChanged<Branch> onCreate;
  final ValueChanged<Branch> onEdit;
  final ValueChanged<Branch> onSwitch;
  final ValueChanged<Branch> onToggleActive;

  @override
  Widget build(BuildContext context) {
    final current = branches.where((branch) => branch.isCurrent).firstOrNull;
    final wizardSeed =
        current ??
        branches.where((branch) => branch.isActive).firstOrNull ??
        branches.first;
    final canCreate =
        wizardSeed.role == 'owner' &&
        (current?.canManage ?? branches.any((branch) => branch.canManage));
    final busy = switchingBranchId != null || togglingBranchId != null;

    if (inPusat) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (offline)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningSurface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: const Text(
                  'Sambungkan internet untuk membuat, mengubah, atau menonaktifkan cabang.',
                  style: TextStyle(
                    color: AppColors.warningOn,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            _BranchList(
              branches: branches,
              inPusat: true,
              busy: busy,
              switchingBranchId: switchingBranchId,
              togglingBranchId: togglingBranchId,
              onCreate: canCreate ? () => onCreate(wizardSeed) : null,
              onEdit: onEdit,
              onSwitch: onSwitch,
              onToggleActive: onToggleActive,
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final content = <Widget>[
          if (current != null)
            _ActiveBranchSummary(branch: current, onEdit: onEdit),
          _BranchList(
            branches: branches,
            inPusat: false,
            busy: busy,
            switchingBranchId: switchingBranchId,
            togglingBranchId: togglingBranchId,
            onCreate:
                current != null && current.role == 'owner' && current.canManage
                ? () => onCreate(current)
                : null,
            onEdit: onEdit,
            onSwitch: onSwitch,
            onToggleActive: onToggleActive,
          ),
        ];

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: constraints.maxWidth >= 760 && current != null
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 320, child: content.first),
                    const SizedBox(width: 24),
                    Expanded(child: content.last),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (current != null) ...[
                      content.first,
                      const SizedBox(height: 20),
                    ],
                    content.last,
                  ],
                ),
        );
      },
    );
  }
}

class _ActiveBranchSummary extends StatelessWidget {
  const _ActiveBranchSummary({required this.branch, required this.onEdit});

  final Branch branch;
  final ValueChanged<Branch> onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.accentContainer,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppColors.accent, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cabang aktif',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 12),
          Text(branch.name, style: Theme.of(context).textTheme.headlineSmall),
          if (branch.organizationName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              branch.organizationName,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: 16),
          _BranchDetail(icon: Icons.place_outlined, text: branch.address),
          _BranchDetail(icon: Icons.phone_outlined, text: branch.phone),
          const SizedBox(height: 12),
          Text(
            'Data produk, transaksi, stok, dan laporan mengikuti cabang ini.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
          if (branch.canManage) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => onEdit(branch),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Ubah'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BranchList extends StatelessWidget {
  const _BranchList({
    required this.branches,
    required this.inPusat,
    required this.busy,
    required this.switchingBranchId,
    required this.togglingBranchId,
    required this.onCreate,
    required this.onEdit,
    required this.onSwitch,
    required this.onToggleActive,
  });

  final List<Branch> branches;
  final bool inPusat;
  final bool busy;
  final String? switchingBranchId;
  final String? togglingBranchId;
  final VoidCallback? onCreate;
  final ValueChanged<Branch> onEdit;
  final ValueChanged<Branch> onSwitch;
  final ValueChanged<Branch> onToggleActive;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Semua cabang', style: Theme.of(context).textTheme.titleLarge),
            if (onCreate != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: busy ? null : onCreate,
                icon: const Icon(Icons.add_business_outlined, size: 18),
                label: const Text('Buat cabang'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final branch in branches) ...[
          _BranchCard(
            key: ValueKey('branch-${branch.id}'),
            branch: branch,
            inPusat: inPusat,
            switching: switchingBranchId == branch.id,
            toggling: togglingBranchId == branch.id,
            busy: busy,
            onEdit: onEdit,
            onSwitch: onSwitch,
            onToggleActive: onToggleActive,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _BranchCard extends StatelessWidget {
  const _BranchCard({
    super.key,
    required this.branch,
    required this.inPusat,
    required this.switching,
    required this.toggling,
    required this.busy,
    required this.onEdit,
    required this.onSwitch,
    required this.onToggleActive,
  });

  final Branch branch;
  final bool inPusat;
  final bool switching;
  final bool toggling;
  final bool busy;
  final ValueChanged<Branch> onEdit;
  final ValueChanged<Branch> onSwitch;
  final ValueChanged<Branch> onToggleActive;

  @override
  Widget build(BuildContext context) {
    final region = [
      branch.city?.trim() ?? '',
      branch.province?.trim() ?? '',
    ].where((part) => part.isNotEmpty).join(', ');
    final location = [
      branch.address?.trim() ?? '',
      region,
    ].where((part) => part.isNotEmpty).join(', ');
    final highlightCurrent = !inPusat && branch.isCurrent;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: highlightCurrent ? AppColors.accent : AppColors.border,
          width: highlightCurrent ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final name = Text(
                branch.name,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              );
              final status = inPusat
                  ? _StatusLabel(
                      text: branch.isActive ? 'Aktif' : 'Nonaktif',
                      emphasized: branch.isActive,
                      useSuccessTone: branch.isActive,
                    )
                  : _StatusLabel(
                      text: branch.isCurrent
                          ? 'Aktif saat ini'
                          : _roleLabel(branch.role),
                      emphasized: branch.isCurrent,
                    );

              final textScale =
                  (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
                    1.0,
                    2.5,
                  );
              if (constraints.maxWidth < 320 * textScale) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, const SizedBox(height: 8), status],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 8),
                  status,
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          _BranchDetail(
            icon: Icons.place_outlined,
            text: inPusat ? location : branch.address,
          ),
          _BranchDetail(icon: Icons.phone_outlined, text: branch.phone),
          const SizedBox(height: 12),
          if (inPusat)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (branch.canManage) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: busy ? null : () => onEdit(branch),
                    child: const Text('Ubah'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: branch.isActive
                          ? AppColors.errorText
                          : AppColors.textPrimary,
                    ),
                    onPressed: busy ? null : () => onToggleActive(branch),
                    child: toggling
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(branch.isActive ? 'Nonaktifkan' : 'Aktifkan'),
                  ),
                ],
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (branch.canManage && !branch.isCurrent)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => onEdit(branch),
                    child: const Text('Ubah'),
                  ),
                if (!branch.isCurrent)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: busy ? null : () => onSwitch(branch),
                    child: switching
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Gunakan cabang'),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  String _roleLabel(String role) {
    return switch (role) {
      'owner' => 'Pemilik',
      'admin' => 'Admin',
      'manager' => 'Manajer',
      'cashier' => 'Kasir',
      'warehouse' => 'Gudang',
      _ => 'Staf',
    };
  }
}

class _BranchDetail extends StatelessWidget {
  const _BranchDetail({required this.icon, required this.text});

  final IconData icon;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final value = text?.trim() ?? '';
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({
    required this.text,
    required this.emphasized,
    this.useSuccessTone = false,
  });

  final String text;
  final bool emphasized;
  final bool useSuccessTone;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    if (useSuccessTone) {
      bg = AppColors.successDim;
      fg = const Color(0xFF15803D);
    } else if (emphasized) {
      bg = AppColors.accentContainer;
      fg = AppColors.accent;
    } else {
      bg = AppColors.surfaceLight;
      fg = AppColors.textSecondary;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Memuat daftar cabang...'),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: 12),
            const Text(
              'Daftar cabang belum dapat dimuat',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Periksa koneksi lalu coba lagi. Cabang aktif Anda tidak diubah.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onRetry,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.store_mall_directory_outlined, size: 44),
            SizedBox(height: 12),
            Text(
              'Belum ada cabang yang dapat diakses',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 6),
            Text(
              'Minta pemilik organisasi menambahkan Anda ke cabang yang sesuai.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
