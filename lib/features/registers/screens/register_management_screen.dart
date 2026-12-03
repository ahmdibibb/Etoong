import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/register.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';
import '../widgets/register_form_dialog.dart';
import '../widgets/register_status_dialog.dart';

class RegisterManagementScreen extends ConsumerWidget {
  const RegisterManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registersAsync = ref.watch(registerManagementProvider);
    final selectedId = ref.watch(selectedRegisterProvider).value?.id;
    // Mutasi register memakai `store.settings`; peran hanya label.
    final canMutate = canWidget(ref, Perm.storeSettings);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width < 600 ? 16 : 20,
                  16,
                  MediaQuery.sizeOf(context).width < 600 ? 16 : 20,
                  24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ScreenHeader(
                      canMutate: canMutate,
                      onCreate: () => _showRegisterForm(context, ref),
                    ),
                    const SizedBox(height: 20),
                    if (!canMutate) ...[
                      const _ReadOnlyNotice(),
                      const SizedBox(height: 16),
                    ],
                    registersAsync.when(
                      loading: () => const _LoadingState(),
                      error: (_, _) => _ErrorState(
                        onRetry: () => ref
                            .read(registerManagementProvider.notifier)
                            .refresh(),
                      ),
                      data: (registers) {
                        if (registers.isEmpty) {
                          return _EmptyState(canMutate: canMutate);
                        }
                        return _RegisterContent(
                          registers: registers,
                          selectedId: selectedId,
                          canMutate: canMutate,
                          onEdit: (register) => _showRegisterForm(
                            context,
                            ref,
                            register: register,
                          ),
                          onSetActive: (register) =>
                              _showStatusDialog(context, ref, register),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showRegisterForm(
    BuildContext context,
    WidgetRef ref, {
    Register? register,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => RegisterFormDialog(
        register: register,
        onSubmit: ({required code, required name}) async {
          final notifier = ref.read(registerManagementProvider.notifier);
          final error = register == null
              ? await notifier.create(code: code, name: name)
              : await notifier.updateRegister(
                  registerId: register.id,
                  code: code,
                  name: name,
                );
          if (error == null && context.mounted) {
            showOutletChangeNotice(
              context,
              ref,
              'register',
              messenger: messenger,
            );
          }
          return error;
        },
      ),
    );
  }

  Future<void> _showStatusDialog(
    BuildContext context,
    WidgetRef ref,
    Register register,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => RegisterStatusDialog(
        register: register,
        onSubmit: ({required isActive, reason}) async {
          final error = await ref
              .read(registerManagementProvider.notifier)
              .setActive(
                register: register,
                isActive: isActive,
                reason: reason,
              );
          if (error == null && context.mounted) {
            showOutletChangeNotice(
              context,
              ref,
              'register',
              messenger: messenger,
            );
          }
          return error;
        },
      ),
    );
  }
}

class _ScreenHeader extends StatelessWidget {
  const _ScreenHeader({required this.canMutate, required this.onCreate});

  final bool canMutate;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final titleRow = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!context.isTablet) ...[
              const AppHamburgerButton(),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Register kasir',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (constraints.maxWidth >= 600) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Kelola laci dan lihat kasir yang masih terbuka '
                      'pada cabang aktif.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
        final compactTitle = constraints.maxWidth < 600
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleRow,
                  const SizedBox(height: 8),
                  Text(
                    'Kelola laci dan lihat kasir yang masih terbuka '
                    'pada cabang aktif.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              )
            : titleRow;
        if (!canMutate) return compactTitle;

        final action = FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Tambah register'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            backgroundColor: AppColors.textPrimary,
            foregroundColor: Colors.white,
          ),
        );

        if (constraints.maxWidth < 600) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [compactTitle, const SizedBox(height: 16), action],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleRow),
            const SizedBox(width: 20),
            action,
          ],
        );
      },
    );
  }
}

class _ReadOnlyNotice extends StatelessWidget {
  const _ReadOnlyNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        'Anda dapat memantau register; perubahan memerlukan izin pengaturan '
        'toko.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
      ),
    );
  }
}

class _RegisterContent extends StatelessWidget {
  const _RegisterContent({
    required this.registers,
    required this.selectedId,
    required this.canMutate,
    required this.onEdit,
    required this.onSetActive,
  });

  final List<Register> registers;
  final String? selectedId;
  final bool canMutate;
  final ValueChanged<Register> onEdit;
  final ValueChanged<Register> onSetActive;

  @override
  Widget build(BuildContext context) {
    final activeCount = registers.where((item) => item.isActive).length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${registers.length} register · $activeCount aktif',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var index = 0; index < registers.length; index++) ...[
                    _RegisterRow(
                      key: ValueKey('register-row-${registers[index].id}'),
                      register: registers[index],
                      selected: registers[index].id == selectedId,
                      canMutate: canMutate,
                      wide: wide,
                      onEdit: () => onEdit(registers[index]),
                      onSetActive: () => onSetActive(registers[index]),
                    ),
                    if (index != registers.length - 1)
                      const Divider(height: 1, color: AppColors.border),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RegisterRow extends StatelessWidget {
  const _RegisterRow({
    super.key,
    required this.register,
    required this.selected,
    required this.canMutate,
    required this.wide,
    required this.onEdit,
    required this.onSetActive,
  });

  final Register register;
  final bool selected;
  final bool canMutate;
  final bool wide;
  final VoidCallback onEdit;
  final VoidCallback onSetActive;

  @override
  Widget build(BuildContext context) {
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          register.name,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 3),
        Text(register.code, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    final statuses = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _StatusLabel(
          text: register.isActive ? 'Aktif' : 'Nonaktif',
          tone: register.isActive ? _StatusTone.positive : _StatusTone.neutral,
        ),
        if (register.hasOpenShift)
          const _StatusLabel(text: 'Kasir terbuka', tone: _StatusTone.warning),
        if (selected)
          const _StatusLabel(text: 'Perangkat ini', tone: _StatusTone.accent),
      ],
    );
    final actions = canMutate
        ? Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: wide ? WrapAlignment.end : WrapAlignment.start,
            children: [
              TextButton(
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  foregroundColor: AppColors.textPrimary,
                ),
                child: const Text('Ubah'),
              ),
              TextButton(
                key: ValueKey('register-status-${register.id}'),
                onPressed: register.hasOpenShift && register.isActive
                    ? null
                    : onSetActive,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  foregroundColor: register.isActive
                      ? AppColors.error
                      : AppColors.textPrimary,
                ),
                child: Text(
                  register.hasOpenShift && register.isActive
                      ? 'Tutup kasir dahulu'
                      : register.isActive
                      ? 'Nonaktifkan'
                      : 'Aktifkan',
                ),
              ),
            ],
          )
        : null;

    if (!wide) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            identity,
            const SizedBox(height: 10),
            statuses,
            if (actions != null) ...[const SizedBox(height: 8), actions],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(flex: 4, child: identity),
          const SizedBox(width: 16),
          Expanded(flex: 3, child: statuses),
          if (actions != null) ...[
            const SizedBox(width: 16),
            Flexible(flex: 3, child: actions),
          ],
        ],
      ),
    );
  }
}

enum _StatusTone { positive, neutral, warning, accent }

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.text, required this.tone});

  final String text;
  final _StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      _StatusTone.positive => (
        const Color(0xFFDCFCE7),
        const Color(0xFF166534),
      ),
      _StatusTone.warning => (const Color(0xFFFFF7E6), const Color(0xFF7A3E00)),
      _StatusTone.accent => (AppColors.accentContainer, AppColors.accent),
      _StatusTone.neutral => (AppColors.surfaceLight, AppColors.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: foreground,
        ),
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Memuat daftar register...',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        for (var index = 0; index < 3; index++) ...[
          Container(
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: AppColors.border),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daftar register belum dapat dimuat',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Periksa koneksi lalu coba lagi. Pilihan register perangkat '
              'tidak diubah.',
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                foregroundColor: AppColors.textPrimary,
              ),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.canMutate});

  final bool canMutate;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Belum ada register di cabang ini',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              canMutate
                  ? 'Tambahkan register pertama sebelum perangkat kasir '
                        'membuka kasir.'
                  : 'Perubahan register memerlukan izin pengaturan toko.',
            ),
          ],
        ),
      ),
    );
  }
}
