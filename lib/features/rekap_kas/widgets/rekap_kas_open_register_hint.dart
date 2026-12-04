import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../screens/pos/widgets/open_cash_register_popup.dart';
import '../../cash_shift/providers/cash_register_status_provider.dart';

/// Banner peringatan laci kasir memakai `warningSurface` (`#FEF3C7`) dan
/// `OutlinedButton` kecil (`radius 10`, area sentuh >= 48 dp) untuk "Buka Kasir".
class RekapKasRegisterWarningBanner extends StatelessWidget {
  const RekapKasRegisterWarningBanner({
    super.key,
    required this.status,
    this.closedMessage,
  });

  final CashRegisterStatus status;
  final String? closedMessage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.lock_clock_outlined,
              size: 18,
              color: AppColors.onWarningSurface,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: CashRegisterNotice(
              status: status,
              closedMessage: closedMessage,
              outlinedAction: true,
              textColor: AppColors.onWarningSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class RekapKasOpenRegisterHint extends ConsumerWidget {
  const RekapKasOpenRegisterHint({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cashRegisterStatusProvider);
    if (status.mode == CashRegisterMode.open ||
        status.mode == CashRegisterMode.noPermission) {
      return const SizedBox.shrink();
    }
    return RekapKasRegisterWarningBanner(
      status: status,
      closedMessage: 'Buka kasir dulu sebelum mencatat pengeluaran.',
    );
  }
}
