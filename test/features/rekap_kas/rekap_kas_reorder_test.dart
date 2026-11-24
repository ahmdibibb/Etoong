import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/rekap_kas/models/daily_expense.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:etoong/features/rekap_kas/screens/rekap_kas_screen.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/utils/date_range.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Daftar pengeluaran bisa berubah urutan setelah provider diinvalidasi. Setiap
/// `Dismissible` wajib tetap menjadi anak langsung `ListView` dan memakai `Key`
/// id pengeluaran, supaya state geser tidak direset saat urutan berubah.

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

class _EmptyCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _ReorderableRepository implements RekapKasRepository {
  _ReorderableRepository(this.expenses);

  List<DailyExpense> expenses;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async {
    return DailySummary(
      date: DateRange.nowJakarta(),
      totalIncome: 0,
      totalExpenses: expenses.fold(0, (sum, e) => sum + e.amount),
      netProfit: 0,
      transactionCount: 0,
      expenses: expenses,
    );
  }

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async => expenses;

  @override
  Future<void> deleteExpense(String id, DateTime expenseDate) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DailyExpense _expense(String id) {
  final today = DateRange.nowJakarta();
  return DailyExpense(
    id: id,
    expenseDate: today,
    categoryId: 'category',
    amount: 10000,
    createdAt: today,
  );
}

typedef _Harness = ({ProviderContainer container, _ReorderableRepository repo});

Future<_Harness> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository = _ReorderableRepository([_expense('expense-1')]);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      currentUserProvider.overrideWithValue(null),
      currentUserIdProvider.overrideWithValue(null),
      cartProvider.overrideWith(_EmptyCartNotifier.new),
      rekapKasRepositoryProvider.overrideWithValue(repository),
      storeAccessProvider.overrideWith(
        () => _AccessNotifier(StoreRole.owner, {
          Perm.reportsView,
          Perm.expensesRecord,
          Perm.expensesManage,
        }),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: RekapKasScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, repo: repository);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('daftar ponsel mempertahankan state geser ketika urutan berubah', (
    tester,
  ) async {
    final harness = await _pump(tester);
    final item = find.byKey(const Key('expense-1'));
    expect(item, findsOneWidget);

    final swipeState = tester.state<State<Dismissible>>(item);

    harness.repo.expenses = [_expense('expense-2'), _expense('expense-1')];
    harness.container.invalidate(dailySummaryProvider);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('expense-1')), findsOneWidget);
    expect(tester.state<State<Dismissible>>(item), same(swipeState));
  });
}
