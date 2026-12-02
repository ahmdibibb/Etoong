import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../screens/pos/widgets/open_cash_register_popup.dart';
import '../../../utils/app_error_message.dart';
import '../../activity_log/providers/activity_log_provider.dart';
import '../../devices/providers/device_providers.dart';
import '../../lock/providers/lock_provider.dart';
import '../models/cash_shift.dart';
import '../providers/cash_register_status_provider.dart';
import '../providers/cash_shift_providers.dart';
import '../screens/close_cash_register_panel.dart';

Future<void> showOpenCashier(BuildContext context, WidgetRef ref) async {
  if (!ref.read(canProvider(Perm.shiftOpen)) || ref.read(isOfflineProvider)) {
    return;
  }
  final user = ref.read(currentUserIdProvider);
  final status = ref.read(cashRegisterStatusProvider);
  if (!status.needsOpening) return;
  var register = status.register;
  if (register == null) {
    final list = ref.read(authorizedRegistersProvider).asData?.value;
    if (list == null || list.isEmpty) return;
    register = await pickCashRegister(context, list);
    if (register == null ||
        !context.mounted ||
        ref.read(currentUserIdProvider) != user) {
      return;
    }
    try {
      await ref.read(selectedRegisterProvider.notifier).select(register);
      final active = await ref.read(activeShiftProvider.future);
      if (active?.isOpen == true) return;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
      return;
    }
  }
  if (!context.mounted || ref.read(currentUserIdProvider) != user) return;
  await showDialog<void>(
    context: context,
    builder: (_) => OpenCashRegisterPopup(register: register!),
  );
}

Future<bool> showCloseCashier(BuildContext context, CashShift shift) async {
  final panel = CloseCashRegisterPanel(shift: shift);
  if (MediaQuery.sizeOf(context).width >= 600) {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 16,
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 720,
              height: MediaQuery.sizeOf(context).height - 32,
              child: panel,
            ),
          ),
        ) ==
        true;
  }
  return await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => panel),
      ) ==
      true;
}

enum _ExitAction { exit, close, lock, refresh }

Future<bool> confirmCashierExit(
  BuildContext context,
  WidgetRef ref, {
  bool confirmWhenClosed = true,
}) async {
  final status = ref.read(cashRegisterStatusProvider);
  final userId = ref.read(currentUserIdProvider);
  final offline = ref.read(isOfflineProvider);
  final ownsRegister = status.mode == CashRegisterMode.open;
  final unknown =
      status.mode == CashRegisterMode.loading ||
      status.mode == CashRegisterMode.error;
  if (!ownsRegister && !unknown && !confirmWhenClosed) return true;

  final (message, label, action) = switch ((ownsRegister, unknown, offline)) {
    (true, _, true) => (
      'Sambungkan internet untuk menutup kasir.',
      'Kunci layar',
      _ExitAction.lock,
    ),
    (true, _, false) => (
      'Tutup kasir dulu sebelum keluar. Laporan kasir harus ditutup supaya '
          'uang laci bisa dicocokkan.',
      'Tutup Kasir',
      _ExitAction.close,
    ),
    (_, true, _) => (
      'Status kasir belum diketahui. Muat ulang sebelum keluar.',
      'Muat ulang',
      _ExitAction.refresh,
    ),
    _ => ('Yakin mau keluar?', 'Keluar', _ExitAction.exit),
  };
  final choice = await showDialog<_ExitAction>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Keluar Kasir'),
      content: Text(message),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogContext).pop(action),
          child: Text(label),
        ),
      ],
    ),
  );
  if (!context.mounted || ref.read(currentUserIdProvider) != userId) {
    return false;
  }
  switch (choice) {
    case _ExitAction.lock:
      Scaffold.maybeOf(context)?.closeDrawer();
      ref.read(lockProvider.notifier).lock();
      return false;
    case _ExitAction.refresh:
      refreshCashRegisterStatus(ref);
      return false;
    case _ExitAction.close:
      final latest = ref.read(cashRegisterStatusProvider);
      if (latest.mode != CashRegisterMode.open ||
          latest.shift?.id != status.shift?.id ||
          latest.shift == null ||
          ref.read(isOfflineProvider)) {
        return false;
      }
      return showCloseCashier(context, latest.shift!);
    case _ExitAction.exit:
      return switch (ref.read(cashRegisterStatusProvider).mode) {
        CashRegisterMode.open ||
        CashRegisterMode.loading ||
        CashRegisterMode.error => false,
        _ => true,
      };
    case null:
      return false;
  }
}

void refreshCashRegisterStatus(WidgetRef ref) {
  if (ref.read(storeAccessProvider).hasError) {
    ref.invalidate(storeAccessProvider);
  }
  ref.invalidate(authorizedRegistersProvider);
  ref.invalidate(selectedRegisterProvider);
  ref.invalidate(activeShiftProvider);
}

Future<void> leaveCashier(BuildContext context, WidgetRef ref) async {
  final token = ref.read(deviceTokenProvider).asData?.value;
  if (token == null) return;
  final userId = ref.read(currentUserIdProvider);
  if (!await confirmCashierExit(context, ref) ||
      !context.mounted ||
      ref.read(currentUserIdProvider) != userId ||
      ref.read(deviceTokenProvider).asData?.value != token) {
    return;
  }
  final container = ProviderScope.containerOf(context, listen: false);
  final epoch = container.read(authEpochProvider);
  Scaffold.maybeOf(context)?.closeDrawer();
  if (!container.read(isOfflineProvider)) {
    try {
      await container
          .read(activityLogRepositoryProvider)
          .logCashierExit()
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // The audit is optional; releasing the cashier session is not.
    }
  }
  try {
    if (container.read(authEpochProvider) != epoch ||
        container.read(currentUserIdProvider) != userId ||
        container.read(deviceTokenProvider).asData?.value != token) {
      return;
    }
    await container.read(authNotifierProvider.notifier).signOut();
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tidak dapat keluar. Coba lagi.')),
    );
  }
}
