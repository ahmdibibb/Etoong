import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../../providers/branch_provider.dart';
import '../../../widgets/hamburger_button.dart';
import '../widgets/branch_form_dialog.dart';

class BranchManagementScreen extends ConsumerStatefulWidget {
  const BranchManagementScreen({super.key});

  @override
  ConsumerState<BranchManagementScreen> createState() =>
      _BranchManagementScreenState();
}

class _BranchManagementScreenState
    extends ConsumerState<BranchManagementScreen> {
  String? _switchingBranchId;

  @override
  Widget build(BuildContext context) {
    final branchesAsync = ref.watch(branchesProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _ScreenHeader(),
                  const SizedBox(height: 20),
                  Expanded(
                    child: branchesAsync.when(
                      loading: () => const _LoadingState(),
                      error: (error, _) => _ErrorState(
                        onRetry: () =>
                            ref.read(branchesProvider.notifier).refresh(),
                      ),
                      data: (branches) {
                        if (branches.isEmpty) return const _EmptyState();
                        return _BranchContent(
                          branches: branches,
                          switchingBranchId: _switchingBranchId,
                          onCreate: () => _showBranchForm(),
                          onEdit: (branch) => _showBranchForm(branch: branch),
                          onSwitch: _switchBranch,
                        );
                      },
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

  Future<void> _switchBranch(Branch branch) async {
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
          content: Text(
            error ?? 'Cabang aktif diganti ke ${branch.name}',
          ),
          backgroundColor: error == null ? AppColors.textPrimary : AppColors.error,
        ),
      );
  }

  Future<void> _showBranchForm({Branch? branch}) async {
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
              if (branch == null) {
                return notifier.createBranch(
                  name: name,
                  address: address,
                  phone: phone,
                  businessType: businessType,
                  inventoryEnabled: inventoryEnabled,
                );
              }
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
  const _ScreenHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppHamburgerButton(),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cabang', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Pilih lokasi kerja aktif dan kelola profil cabang organisasi.',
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
    required this.switchingBranchId,
    required this.onCreate,
    required this.onEdit,
    required this.onSwitch,
  });

  final List<Branch> branches;
  final String? switchingBranchId;
  final VoidCallback onCreate;
  final ValueChanged<Branch> onEdit;
  final ValueChanged<Branch> onSwitch;

  @override
  Widget build(BuildContext context) {
    final current = branches.where((branch) => branch.isCurrent).firstOrNull;
    final canManage = branches.any((branch) => branch.canManage);

    return LayoutBuilder(
      builder: (context, constraints) {
        final content = <Widget>[
          if (current != null)
            _ActiveBranchSummary(branch: current, onEdit: onEdit),
          _BranchList(
            branches: branches,
            switchingBranchId: switchingBranchId,
            onCreate: canManage ? onCreate : null,
            onEdit: onEdit,
            onSwitch: onSwitch,
          ),
        ];

        if (constraints.maxWidth >= 760 && current != null) {
          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 320, child: content.first),
                const SizedBox(width: 24),
                Expanded(child: content.last),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (current != null) ...[
              content.first,
              const SizedBox(height: 20),
            ],
            content.last,
          ],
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
          Text(
            branch.name,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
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
              height: 44,
              child: OutlinedButton.icon(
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
    required this.switchingBranchId,
    required this.onCreate,
    required this.onEdit,
    required this.onSwitch,
  });

  final List<Branch> branches;
  final String? switchingBranchId;
  final VoidCallback? onCreate;
  final ValueChanged<Branch> onEdit;
  final ValueChanged<Branch> onSwitch;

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
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add_business_outlined, size: 18),
                  label: const Text('Tambah cabang'),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final branch in branches) ...[
          _BranchCard(
            key: ValueKey('branch-${branch.id}'),
            branch: branch,
            switching: switchingBranchId == branch.id,
            switchDisabled: switchingBranchId != null,
            onEdit: onEdit,
            onSwitch: onSwitch,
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
    required this.switching,
    required this.switchDisabled,
    required this.onEdit,
    required this.onSwitch,
  });

  final Branch branch;
  final bool switching;
  final bool switchDisabled;
  final ValueChanged<Branch> onEdit;
  final ValueChanged<Branch> onSwitch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: branch.isCurrent ? AppColors.accent : AppColors.border,
          width: branch.isCurrent ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final name = Text(
                branch.name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              );
              final status = _StatusLabel(
                text: branch.isCurrent
                    ? 'Aktif saat ini'
                    : _roleLabel(branch.role),
                emphasized: branch.isCurrent,
              );

              if (constraints.maxWidth < 320) {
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
          _BranchDetail(icon: Icons.place_outlined, text: branch.address),
          _BranchDetail(icon: Icons.phone_outlined, text: branch.phone),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (branch.canManage && !branch.isCurrent)
                SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () => onEdit(branch),
                    child: const Text('Ubah'),
                  ),
                ),
              if (!branch.isCurrent)
                SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: switchDisabled ? null : () => onSwitch(branch),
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
  const _StatusLabel({required this.text, required this.emphasized});

  final String text;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: emphasized ? AppColors.accentContainer : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: emphasized ? AppColors.accent : AppColors.textSecondary,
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
            SizedBox(
              height: 44,
              child: FilledButton(
                onPressed: onRetry,
                child: const Text('Coba lagi'),
              ),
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
