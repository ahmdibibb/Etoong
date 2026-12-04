import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../../features/cash_shift/widgets/opening_cash_sheet.dart';
import '../../../models/register.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../utils/idempotency.dart';

class OpenCashRegisterPopup extends ConsumerStatefulWidget {
  const OpenCashRegisterPopup({super.key, required this.register});

  final Register register;

  @override
  ConsumerState<OpenCashRegisterPopup> createState() =>
      _OpenCashRegisterPopupState();
}

class _OpenCashRegisterPopupState extends ConsumerState<OpenCashRegisterPopup> {
  bool _saving = false;
  String? _error;
  (int, String?)? _lastInput;
  String? _retryKey;

  Future<void> _open(int amount, [String? notes]) async {
    if (_saving) return;
    if (ref.read(selectedRegisterProvider).asData?.value?.id !=
            widget.register.id ||
        !ref.read(canProvider(Perm.shiftOpen))) {
      setState(() => _error = 'Pilihan laci berubah. Tutup dan coba lagi.');
      return;
    }
    final status = ref.read(cashRegisterStatusProvider);
    if (status.mode != CashRegisterMode.closed) {
      setState(
        () => _error = status.mode == CashRegisterMode.openByOther
            ? status.occupiedMessage(
                canClose: ref.read(canProvider(Perm.shiftClose)),
              )
            : 'Status laci berubah. Tutup dan coba lagi.',
      );
      return;
    }
    final input = (amount, notes);
    if (_lastInput != input) {
      _retryKey = Idempotency.newKey('shift-open');
      _lastInput = input;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await ref
        .read(cashShiftActionsProvider.notifier)
        .openShift(
          openingCash: amount,
          notes: notes,
          idempotencyKey: _retryKey!,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error == null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dialogShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
    );
    final name = ref.watch(profileProvider).value?.fullName.trim() ?? '';
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        shape: dialogShape,
        scrollable: true,
        title: Text(
          name.isEmpty
              ? 'Sudah siap menerima pesanan?'
              : 'Halo $name, sudah siap menerima pesanan?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.register.name} · Modal awal Rp0'),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              shape: buttonShape,
            ),
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Nanti'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              shape: buttonShape,
            ),
            onPressed: _saving
                ? null
                : () async {
                    final input = await showModalBottomSheet<(int, String?)>(
                      context: context,
                      useSafeArea: true,
                      isScrollControlled: true,
                      showDragHandle: true,
                      builder: (_) => const OpeningCashSheet(),
                    );
                    if (input != null && mounted) {
                      await _open(input.$1, input.$2);
                    }
                  },
            child: const Text('Isi modal awal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              shape: buttonShape,
            ),
            onPressed: _saving ? null : () => _open(0),
            child: Text(_saving ? 'Membuka kasir…' : 'Buka Kasir'),
          ),
        ],
      ),
    );
  }
}

class CashRegisterNotice extends ConsumerWidget {
  const CashRegisterNotice({
    super.key,
    required this.status,
    this.closedMessage,
    this.outlinedAction = false,
    this.textColor,
  });

  final CashRegisterStatus status;
  final String? closedMessage;
  final bool outlinedAction;
  final Color? textColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stale = status.shift?.isStale == true;
    final occupied = status.mode == CashRegisterMode.openByOther;
    final canClose = ref.watch(canProvider(Perm.shiftClose));
    final offline = ref.watch(isOfflineProvider);
    final canSelectRegister = ref.watch(canProvider(Perm.shiftManage));
    final manage =
        canSelectRegister &&
        ref.watch(canProvider(Perm.storeSettings));
    final text = occupied
        ? status.occupiedMessage(canClose: canClose)
        : stale
        ? 'Kasir kemarin belum ditutup'
        : status.mode == CashRegisterMode.closed && closedMessage != null
        ? closedMessage
        : status.paymentBlockReason(
            canManageRegisters: manage,
            canSelectRegister: canSelectRegister,
          );
    if (text == null) return const SizedBox.shrink();
    final (label, action) = switch (status.mode) {
      CashRegisterMode.openByOther || CashRegisterMode.open
          when (stale || occupied) && canClose =>
        ('Tutup Kasir', () => showCloseCashier(context, status.shift!)),
      CashRegisterMode.noActive when manage => (
        'Kelola laci',
        () => context.push('/settings/registers'),
      ),
      CashRegisterMode.closed || CashRegisterMode.unselected
          when ref.watch(canProvider(Perm.shiftOpen)) =>
        ('Buka Kasir', () => showOpenCashier(context, ref)),
      CashRegisterMode.error => (
        'Coba lagi',
        () => refreshCashRegisterStatus(ref),
      ),
      _ => (null, null),
    };
    final msgStyle = textColor == null
        ? null
        : Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: textColor,
            fontWeight: FontWeight.w500,
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (occupied && stale)
          Text('Kasir kemarin belum ditutup', style: msgStyle),
        Text(text, style: msgStyle),
        if (label != null) ...[
          if (outlinedAction) const SizedBox(height: 10),
          if (outlinedAction)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                foregroundColor: textColor ?? AppColors.onWarningSurface,
                side: BorderSide(
                  color: (textColor ?? AppColors.onWarningSurface).withValues(
                    alpha: 0.45,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
              onPressed: offline ? null : action,
              child: Text(label),
            )
          else
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: offline ? null : action,
              child: Text(label),
            ),
        ],
        if (occupied)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: offline ? null : () => ref.invalidate(activeShiftProvider),
            child: const Text('Muat ulang'),
          ),
      ],
    );
  }
}

class OccupiedCashRegisterDialog extends ConsumerWidget {
  const OccupiedCashRegisterDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cashRegisterStatusProvider);
    final canClose = ref.watch(canProvider(Perm.shiftClose));
    final offline = ref.watch(isOfflineProvider);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
    );
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      ),
      scrollable: true,
      title: Text(
        status.shift?.isStale == true
            ? 'Kasir kemarin belum ditutup'
            : 'Laci masih terbuka',
      ),
      content: Text(
        status.mode == CashRegisterMode.openByOther
            ? status.occupiedMessage(canClose: canClose)
            : 'Status laci berubah. Kembali ke kasir.',
      ),
      actions: [
        if (status.mode == CashRegisterMode.openByOther)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              shape: buttonShape,
            ),
            onPressed: offline
                ? null
                : () {
                    Navigator.of(context).pop();
                    ref.invalidate(activeShiftProvider);
                  },
            child: const Text('Muat ulang'),
          ),
        if (canClose && status.mode == CashRegisterMode.openByOther)
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              shape: buttonShape,
            ),
            onPressed: offline ? null : () => Navigator.of(context).pop(true),
            child: const Text('Tutup Kasir'),
          )
        else
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              shape: buttonShape,
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Kembali'),
          ),
      ],
    );
  }
}

Future<Register?> pickCashRegister(
  BuildContext context,
  List<Register> registers,
) {
  return showDialog<Register>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      ),
      title: const Text('Pilih laci perangkat ini'),
      children: [
        for (final register in registers.where((item) => item.isActive))
          ListTile(
            minTileHeight: 48,
            title: Text(register.name),
            subtitle: Text(register.code),
            onTap: () => Navigator.of(dialogContext).pop(register),
          ),
      ],
    ),
  );
}
