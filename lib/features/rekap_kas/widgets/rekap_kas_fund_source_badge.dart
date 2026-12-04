import 'package:flutter/material.dart';

import '../../../widgets/app_badge.dart';
import '../models/daily_expense.dart';

/// Badge sumber dana ("Uang laci" / "Di luar laci") pada baris pengeluaran.
class RekapKasFundSourceBadge extends StatelessWidget {
  const RekapKasFundSourceBadge({super.key, required this.expense});

  final DailyExpense expense;

  @override
  Widget build(BuildContext context) {
    return AppBadge(
      label: expense.fundSourceLabel,
      tone: expense.isDrawerFund ? AppBadgeTone.warning : AppBadgeTone.neutral,
      compact: true,
    );
  }
}
