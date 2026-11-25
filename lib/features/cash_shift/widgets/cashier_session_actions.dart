import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../screens/pos/widgets/open_shift_gate.dart';
import '../../lock/providers/lock_provider.dart';
import '../models/cash_shift.dart';
import '../providers/cash_shift_providers.dart';
import '../providers/open_shift_gate_provider.dart';
import '../screens/shift_close_flow_sheet.dart';
import 'open_shift_sheet.dart';

Future<void> showOpenCashier(BuildContext context, WidgetRef ref) async {
  final register = ref.read(selectedRegisterProvider).value;
  if (register == null || !ref.read(canProvider(Perm.shiftOpen))) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => OpenShiftSheet(
      enabled: true,
      missingRegister: false,
      greeting: 'Buka kasir di ${register.name}.',
      onOpened: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

Future<bool> showCloseCashier(BuildContext context, CashShift shift) async {
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => ShiftCloseFlowSheet(shift: shift),
      ) ==
      true;
}

/// K17: hanya shift di laci yang dipilih untuk perangkat ini.
Future<bool> confirmCashierExit(
  BuildContext context,
  WidgetRef ref, {
  bool confirmWithoutShift = true,
}) async {
  final gate = ref.read(openShiftGateProvider);
  final shift = gate.ownShift;
  final offline = ref.read(isOfflineProvider);
  final unknown =
      gate.mode == OpenShiftGateMode.loading ||
      gate.mode == OpenShiftGateMode.error;
  if (shift == null && !unknown && !confirmWithoutShift) return true;
  final lockOnly = offline && (shift != null || unknown);
  final String message;
  final String action;
  if (lockOnly) {
    message = 'Sambungkan internet untuk menutup kasir.';
    action = 'Kunci layar';
  } else if (shift != null) {
    message =
        'Tutup kasir dulu sebelum keluar. Laporan kasir harus ditutup '
        'supaya uang laci bisa dicocokkan.';
    action = 'Tutup Kasir';
  } else if (unknown) {
    message = 'Status kasir belum diketahui. Muat ulang sebelum keluar.';
    action = 'Muat ulang';
  } else {
    message = 'Yakin mau keluar?';
    action = 'Keluar';
  }
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Keluar Kasir'),
      content: Text(message),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  if (accepted != true || !context.mounted) return false;
  if (lockOnly) {
    Scaffold.maybeOf(context)?.closeDrawer();
    ref.read(lockProvider.notifier).lock();
    return false;
  }
  if (shift != null) return showCloseCashier(context, shift);
  if (unknown) {
    ref.invalidate(selectedRegisterProvider);
    ref.invalidate(activeShiftProvider);
    return false;
  }
  final latest = ref.read(openShiftGateProvider);
  return latest.ownShift == null &&
      latest.mode != OpenShiftGateMode.loading &&
      latest.mode != OpenShiftGateMode.error;
}

Future<void> leaveCashier(BuildContext context, WidgetRef ref) async {
  final userId = ref.read(currentUserIdProvider);
  if (!await confirmCashierExit(context, ref) ||
      !context.mounted ||
      ref.read(currentUserIdProvider) != userId) {
    return;
  }
  Scaffold.maybeOf(context)?.closeDrawer();
  try {
    await ref.read(authNotifierProvider.notifier).signOut();
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tidak dapat keluar. Coba lagi.')),
    );
  }
}
