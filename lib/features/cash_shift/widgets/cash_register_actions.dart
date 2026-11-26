import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../screens/pos/widgets/open_cash_register_popup.dart';
import '../../../utils/app_error_message.dart';
import '../models/cash_shift.dart';
import '../providers/cash_register_status_provider.dart';
import '../providers/cash_shift_providers.dart';
import '../screens/close_cash_register_flow_sheet.dart';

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
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => CloseCashRegisterFlowSheet(shift: shift),
      ) ==
      true;
}

Future<bool> confirmCashierExit(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Keluar Kasir'),
          content: const Text('Yakin mau keluar?'),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Keluar'),
            ),
          ],
        ),
      ) ==
      true;
}

Future<void> leaveCashier(BuildContext context, WidgetRef ref) async {
  final userId = ref.read(currentUserIdProvider);
  if (!await confirmCashierExit(context) ||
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
