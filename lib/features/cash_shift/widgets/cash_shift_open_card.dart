import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import 'open_shift_sheet.dart';

class CashShiftOpenCard extends StatelessWidget {
  const CashShiftOpenCard({
    super.key,
    required this.enabled,
    required this.missingRegister,
  });

  final bool enabled;
  final bool missingRegister;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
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
              const Expanded(
                child: Text(
                  'Belum ada shift terbuka',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Buka shift sebelum mulai transaksi agar uang laci dapat '
            'direkonsiliasi saat tutup.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          OpenShiftForm(enabled: enabled, missingRegister: missingRegister),
        ],
      ),
    );
  }
}
