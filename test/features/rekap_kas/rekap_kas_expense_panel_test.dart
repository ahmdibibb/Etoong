import 'package:etoong/features/rekap_kas/models/daily_expense.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/widgets/rekap_kas_expense_panel.dart';
import 'package:etoong/utils/date_range.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('pengeluaran mempertahankan state geser ketika urutan berubah', (
    tester,
  ) async {
    final today = DateRange.nowJakarta();
    final first = DailyExpense(
      id: 'expense-1',
      expenseDate: today,
      categoryId: 'category',
      amount: 25000,
      createdAt: today,
    );
    final second = first.copyWith(id: 'expense-2');

    Widget panel(List<DailyExpense> expenses) => MaterialApp(
      home: Scaffold(
        body: RekapKasExpensePanel(
          summary: DailySummary(
            date: today,
            totalIncome: 0,
            totalExpenses: 50000,
            netProfit: -50000,
            transactionCount: 0,
            expenses: expenses,
          ),
          isToday: true,
          canDelete: true,
          canRecord: true,
          onAdd: () {},
          onDelete: (_) async => false,
        ),
      ),
    );

    await tester.pumpWidget(panel([first, second]));
    final item = find.byKey(const Key('expense-1'));
    final swipeState = tester.state<State<Dismissible>>(item);

    await tester.pumpWidget(panel([second, first]));

    expect(tester.state<State<Dismissible>>(item), same(swipeState));
  });
}
