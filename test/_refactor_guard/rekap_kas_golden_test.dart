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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Golden sementara untuk penjaga refactor Rekap Kas.
///
/// Tidak boleh di-update setelah commit baseline; dihapus di commit terakhir
/// branch. Tanggal dikunci di masa lalu supaya teks dari `DateTime.now()`
/// tidak ikut terekam.
final _fixedDate = DateTime(2026, 1, 15);

class _AccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {Perm.reportsView, Perm.expensesRecord, Perm.expensesManage},
  );
}

class _EmptyCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _FakeRekapRepository implements RekapKasRepository {
  _FakeRekapRepository(this.summary);

  final DailySummary summary;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async => summary;

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async =>
      summary.expenses;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DailySummary _filledSummary() {
  return DailySummary(
    date: _fixedDate,
    totalIncome: 500000,
    grossIncome: 500000,
    totalExpenses: 97500,
    netProfit: 402500,
    transactionCount: 4,
    drawerExpenses: 90000,
    nonDrawerExpenses: 7500,
    cashRemaining: 402500,
    expenses: [
      DailyExpense(
        id: 'exp-1',
        expenseDate: _fixedDate,
        categoryId: 'cat-1',
        categoryName: 'Belanja Bahan',
        categoryIcon: '🥬',
        amount: 90000,
        description: 'Sayur pagi',
        createdAt: DateTime(2026, 1, 15, 9, 30),
        fundSource: 'drawer',
      ),
      DailyExpense(
        id: 'exp-2',
        expenseDate: _fixedDate,
        categoryId: 'cat-2',
        categoryName: 'Operasional',
        categoryIcon: '📦',
        amount: 7500,
        description: 'Bensin motor',
        createdAt: DateTime(2026, 1, 15, 14, 5),
        fundSource: 'non_drawer',
        fundSourceNote: 'Uang pemilik',
      ),
    ],
  );
}

DailySummary _emptySummary() => DailySummary(
  date: _fixedDate,
  totalIncome: 500000,
  grossIncome: 500000,
  totalExpenses: 0,
  netProfit: 500000,
  transactionCount: 4,
  cashRemaining: 500000,
  expenses: const [],
);

Future<void> _pump(
  WidgetTester tester, {
  required DailySummary summary,
  required Size size,
  required double textScale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      currentUserProvider.overrideWithValue(null),
      currentUserIdProvider.overrideWithValue(null),
      cartProvider.overrideWith(_EmptyCartNotifier.new),
      rekapKasRepositoryProvider.overrideWithValue(
        _FakeRekapRepository(summary),
      ),
      storeAccessProvider.overrideWith(_AccessNotifier.new),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);
  container.read(selectedDateProvider.notifier).select(_fixedDate);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const RekapKasScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  final viewports = {
    'phone': const Size(360, 800),
    'tablet': const Size(800, 1280),
  };

  for (final viewport in viewports.entries) {
    for (final scale in [1.0, 2.0]) {
      for (final data in {
        'filled': _filledSummary,
        'empty': _emptySummary,
      }.entries) {
        testWidgets('rekap kas ${viewport.key} scale $scale ${data.key}', (
          tester,
        ) async {
          await _pump(
            tester,
            summary: data.value(),
            size: viewport.value,
            textScale: scale,
          );

          await expectLater(
            find.byType(RekapKasScreen),
            matchesGoldenFile(
              'goldens/rekap_kas_${viewport.key}_${data.key}_$scale.png',
            ),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
