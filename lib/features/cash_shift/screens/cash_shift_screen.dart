import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../widgets/app_bar_navigation_lead.dart';
import '../../../utils/responsive.dart';
import '../providers/cash_shift_providers.dart';
import '../widgets/cash_shift_active_card.dart';
import '../widgets/cash_shift_error_box.dart';
import '../widgets/cash_shift_history_tile.dart';
import '../widgets/cash_shift_open_card.dart';
import '../widgets/cash_shift_register_context_card.dart';

/// Layar shift kasir: buka shift, catat kas masuk/keluar, tutup & rekonsiliasi.
///
/// Semua angka dihitung server. Layar ini menampilkan hasil `get_cash_shift_summary_v2`
/// setelah setiap aksi supaya kasir melihat angka yang sama dengan laporan.
class CashShiftScreen extends ConsumerWidget {
  const CashShiftScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeAsync = ref.watch(activeShiftProvider);
    final historyAsync = ref.watch(shiftHistoryProvider);
    final registersAsync = ref.watch(authorizedRegistersProvider);
    final selectedAsync = ref.watch(selectedRegisterProvider);
    final selectedRegister = selectedAsync.asData?.value;
    final canOpen = canWidget(ref, Perm.shiftOpen);
    final canClose = canWidget(ref, Perm.shiftClose);
    final canManageShifts = canWidget(ref, Perm.shiftManage);
    final canMovement = canWidget(ref, Perm.shiftCashMovement);
    final currentUserId = ref.watch(currentUserIdProvider);

    return Scaffold(
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        title: const Text('Shift Kasir'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(selectedRegisterProvider.notifier).refresh();
              ref.read(activeShiftProvider.notifier).refresh();
              ref.read(shiftHistoryProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet ? 900 : double.infinity,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                CashShiftRegisterContextCard(
                  registersAsync: registersAsync,
                  selectedAsync: selectedAsync,
                ),
                const SizedBox(height: 16),
                activeAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => CashShiftErrorBox(
                    message: userMessage(error),
                    onRetry: () =>
                        ref.read(activeShiftProvider.notifier).refresh(),
                  ),
                  data: (shift) => shift == null
                      ? CashShiftOpenCard(
                          enabled: canOpen && selectedRegister != null,
                          missingRegister: selectedRegister == null,
                        )
                      : CashShiftActiveCard(
                          shift: shift,
                          canClose: canClose,
                          canForceClose: canManageShifts,
                          canMovement: canMovement,
                          currentUserId: currentUserId,
                        ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Riwayat shift',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                historyAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => Text(userMessage(error)),
                  data: (shifts) {
                    if (shifts.isEmpty) {
                      return const Text(
                        'Belum ada shift tercatat',
                        style: TextStyle(color: AppColors.textMuted),
                      );
                    }
                    return Column(
                      children: [
                        for (final shift in shifts) CashShiftHistoryTile(shift: shift),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
