import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../utils/app_error_message.dart';
import '../../../features/cash_shift/models/cash_shift.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../features/cash_shift/screens/shift_close_flow_sheet.dart';
import '../../../features/cash_shift/widgets/open_shift_sheet.dart';
import '../../../models/register.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../cart_checkout_actions.dart' show checkoutRegisterShiftBlockReason;

/// Hasil evaluasi gate "Buka Kasir".
///
/// Dipisah dari widget supaya aturannya bisa diuji tanpa merender layar dan
/// supaya gate serta pesan saat bayar memakai satu sumber kebenaran
/// (`checkoutRegisterShiftBlockReason`).
enum OpenShiftGateMode {
  /// Tidak perlu gate: pengguna berhak menjual tetapi shift miliknya terbuka.
  hidden,

  /// Peran tidak berhak membuka shift (mis. `warehouse`/`staff`): POS **tidak**
  /// dikunci, karena gate hanya untuk yang bisa membuka shift.
  notApplicable,

  /// Tidak ada shift terbuka pada register aktif → tawarkan "Buka Kasir".
  needsOpen,

  /// Register belum dipilih / tidak aktif → arahkan ke menu Shift Kasir.
  registerProblem,

  /// Shift terbuka milik orang lain → info; "Tutup paksa" hanya `shift.manage`.
  otherCashier,

  /// Shift aktif tidak sinkron dengan register yang dipilih.
  mismatch,

  /// `activeShiftProvider` gagal dimuat.
  error,

  /// Masih memuat; jangan tampilkan apa pun dulu.
  loading,
}

class OpenShiftGateState {
  const OpenShiftGateState({
    required this.mode,
    this.reason,
    this.shift,
    this.canForceClose = false,
    this.otherCashierName,
  });

  final OpenShiftGateMode mode;
  final String? reason;
  final CashShift? shift;
  final bool canForceClose;
  final String? otherCashierName;

  /// Gate hanya mengunci tampilan untuk mode-mode ini.
  bool get blocksPos =>
      mode == OpenShiftGateMode.needsOpen ||
      mode == OpenShiftGateMode.registerProblem ||
      mode == OpenShiftGateMode.otherCashier ||
      mode == OpenShiftGateMode.mismatch;

  bool get isVisible =>
      mode != OpenShiftGateMode.hidden &&
      mode != OpenShiftGateMode.notApplicable &&
      mode != OpenShiftGateMode.loading;
}

/// Hitung keadaan gate dari state yang sudah dimuat.
///
/// [canOpenShift] berasal dari izin `shift.open` di server. Peran tanpa izin itu
/// tidak pernah terkunci di balik gate.
OpenShiftGateState evaluateOpenShiftGate({
  required bool canOpenShift,
  required bool canManageShift,
  required Register? register,
  required CashShift? shift,
  required String? userId,
  required bool registerLoaded,
  required bool shiftLoaded,
  required Object? error,
  String? otherCashierName,
}) {
  if (error != null) {
    return OpenShiftGateState(
      mode: OpenShiftGateMode.error,
      reason: userMessage(error),
    );
  }
  if (!registerLoaded || !shiftLoaded) {
    return const OpenShiftGateState(mode: OpenShiftGateMode.loading);
  }
  if (!canOpenShift) {
    return const OpenShiftGateState(mode: OpenShiftGateMode.notApplicable);
  }

  final reason = checkoutRegisterShiftBlockReason(
    register: register,
    shift: shift,
    userId: userId,
  );
  if (reason == null) {
    return const OpenShiftGateState(mode: OpenShiftGateMode.hidden);
  }

  if (register == null) {
    return OpenShiftGateState(
      mode: OpenShiftGateMode.registerProblem,
      reason: reason,
    );
  }
  if (!register.isActive) {
    return OpenShiftGateState(
      mode: OpenShiftGateMode.registerProblem,
      reason: reason,
    );
  }
  if (shift != null && shift.isOpen && shift.registerId != register.id) {
    return OpenShiftGateState(
      mode: OpenShiftGateMode.mismatch,
      reason: reason,
      shift: shift,
    );
  }
  if (shift != null && shift.isOpen) {
    return OpenShiftGateState(
      mode: OpenShiftGateMode.otherCashier,
      reason: reason,
      shift: shift,
      canForceClose: canManageShift,
      otherCashierName: otherCashierName,
    );
  }
  return OpenShiftGateState(
    mode: OpenShiftGateMode.needsOpen,
    reason: reason,
  );
}

/// Overlay "Buka Kasir" di atas konten POS.
///
/// Bukan rute baru: konten POS tetap terlihat (diredupkan) di belakang, dan
/// gate hanya menambah jalan keluar — bukan aturan baru. Aturan shift tetap
/// ditegakkan server (`resolve_active_shift`, `close_cash_shift_v3`).
class OpenShiftGate extends ConsumerWidget {
  const OpenShiftGate({super.key, required this.state, required this.child});

  final OpenShiftGateState state;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!state.isVisible) return child;

    return Stack(
      children: [
        // Konten POS tetap dirender; diredupkan dan tidak bisa disentuh.
        AbsorbPointer(
          absorbing: state.blocksPos,
          child: Opacity(opacity: state.blocksPos ? 0.35 : 1, child: child),
        ),
        Positioned.fill(
          child: Material(
            color: Colors.black.withValues(alpha: 0.35),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: _card(context, ref),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final name = (profile?.fullName ?? '').trim();
    final greeting = name.isEmpty
        ? 'Sudah siap menerima pesanan?'
        : 'Halo $name, sudah siap menerima pesanan?';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.warningSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.lock_clock_outlined,
                  size: 18,
                  color: AppColors.warningOn,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _title(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _message(greeting),
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          ..._actions(context, ref),
        ],
      ),
    );
  }

  String _title() {
    switch (state.mode) {
      case OpenShiftGateMode.needsOpen:
        return 'Buka Kasir';
      case OpenShiftGateMode.otherCashier:
        return 'Shift register ini sedang dibuka';
      case OpenShiftGateMode.registerProblem:
        return 'Register belum siap';
      case OpenShiftGateMode.mismatch:
        return 'Shift tidak sesuai register';
      case OpenShiftGateMode.error:
        return 'Gagal memuat shift';
      case OpenShiftGateMode.hidden:
      case OpenShiftGateMode.notApplicable:
      case OpenShiftGateMode.loading:
        return 'Buka Kasir';
    }
  }

  String _message(String greeting) {
    switch (state.mode) {
      case OpenShiftGateMode.needsOpen:
        return '$greeting Buka shift dulu supaya uang laci bisa direkonsiliasi '
            'saat tutup.';
      case OpenShiftGateMode.otherCashier:
        final name = state.otherCashierName;
        return name == null || name.trim().isEmpty
            ? 'Shift register ini sedang dibuka oleh kasir lain. Transaksi baru '
                  'harus dilakukan oleh pembuka shift, atau shift itu ditutup '
                  'lebih dulu.'
            : 'Shift register ini sedang dibuka oleh $name. Transaksi baru harus '
                  'dilakukan oleh pembuka shift, atau shift itu ditutup lebih '
                  'dulu.';
      case OpenShiftGateMode.registerProblem:
        return state.reason ?? 'Pilih register terlebih dahulu.';
      case OpenShiftGateMode.mismatch:
        return state.reason ?? 'Shift aktif tidak sesuai register yang dipilih.';
      case OpenShiftGateMode.error:
        return state.reason ?? 'Gagal memuat shift.';
      case OpenShiftGateMode.hidden:
      case OpenShiftGateMode.notApplicable:
      case OpenShiftGateMode.loading:
        return greeting;
    }
  }

  List<Widget> _actions(BuildContext context, WidgetRef ref) {
    switch (state.mode) {
      case OpenShiftGateMode.needsOpen:
        return [
          FilledButton.icon(
            onPressed: () => _openOpenShiftSheet(context, ref),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Buka Kasir'),
          ),
        ];
      case OpenShiftGateMode.otherCashier:
        return [
          if (state.canForceClose)
            FilledButton.icon(
              onPressed: () => _openForceClose(context, ref),
              icon: const Icon(Icons.lock_outline),
              label: const Text('Tutup paksa'),
            )
          else
            const Text(
              'Minta Manajer menutup shift itu.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
        ];
      case OpenShiftGateMode.registerProblem:
      case OpenShiftGateMode.mismatch:
        return [
          OutlinedButton.icon(
            onPressed: () => context.go('/cash-shift'),
            icon: const Icon(Icons.point_of_sale_outlined),
            label: const Text('Buka menu Shift Kasir'),
          ),
        ];
      case OpenShiftGateMode.error:
        return [
          OutlinedButton.icon(
            onPressed: () => ref.read(activeShiftProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
            label: const Text('Coba lagi'),
          ),
        ];
      case OpenShiftGateMode.hidden:
      case OpenShiftGateMode.notApplicable:
      case OpenShiftGateMode.loading:
        return const [];
    }
  }

  Future<void> _openOpenShiftSheet(BuildContext context, WidgetRef ref) async {
    final register = ref.read(selectedRegisterProvider).asData?.value;
    final canOpen = ref.read(canProvider(Perm.shiftOpen));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => OpenShiftSheet(
        enabled: canOpen && register != null,
        missingRegister: register == null,
        greeting: 'Buka shift pada register ${register?.name ?? '-'}.',
        onOpened: () {
          Navigator.of(context).pop();
          ref.read(activeShiftProvider.notifier).refresh();
        },
      ),
    );
  }

  Future<void> _openForceClose(BuildContext context, WidgetRef ref) async {
    final shift = state.shift;
    if (shift == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ShiftCloseFlowSheet(shift: shift),
    );
    if (!context.mounted) return;
    ref.read(activeShiftProvider.notifier).refresh();
  }
}
