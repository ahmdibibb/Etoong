import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../screens/pos/widgets/open_cash_register_popup.dart';
import '../../cash_shift/providers/cash_register_status_provider.dart';

class RekapKasOpenRegisterHint extends ConsumerWidget {
  const RekapKasOpenRegisterHint({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cashRegisterStatusProvider);
    if (status.mode == CashRegisterMode.open ||
        status.mode == CashRegisterMode.noPermission) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: CashRegisterNotice(
        status: status,
        closedMessage: 'Buka kasir dulu sebelum mencatat pengeluaran.',
      ),
    );
  }
}
