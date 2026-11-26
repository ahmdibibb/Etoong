import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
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

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;
  int refreshCalls = 0;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);

  @override
  Future<void> refresh() async {
    refreshCalls++;
    state = AsyncValue.data(StoreAccess(role: role, permissions: permissions));
  }
}

class _PendingAccessNotifier extends StoreAccessNotifier {
  _PendingAccessNotifier(this.gate);

  final Completer<StoreAccess> gate;

  @override
  Future<StoreAccess> build() => gate.future;
}

class _FailingAccessNotifier extends StoreAccessNotifier {
  int refreshCalls = 0;

  @override
  Future<StoreAccess> build() async {
    throw Exception('PostgrestException(message: izin gagal, code: 42501)');
  }

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _EmptyCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _FakeRekapRepository implements RekapKasRepository {
  _FakeRekapRepository({this.summary, this.expenseError, this.summaryError});

  final DailySummary? summary;
  final Object? expenseError;
  final Object? summaryError;
  int summaryCalls = 0;
  int expenseCalls = 0;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async {
    summaryCalls++;
    if (summaryError != null) throw summaryError!;
    return summary!;
  }

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async {
    expenseCalls++;
    if (expenseError != null) throw expenseError!;
    return summary?.expenses ?? const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DailySummary _summary() {
  final today = DateRange.nowJakarta();
  return DailySummary(
    date: today,
    totalIncome: 500000,
    totalDiscount: 0,
    totalTax: 0,
    grossIncome: 500000,
    totalExpenses: 75000,
    netProfit: 425000,
    transactionCount: 4,
    drawerExpenses: 75000,
    nonDrawerExpenses: 0,
    cashRemaining: 425000,
    expenses: [
      DailyExpense(
        id: 'exp-1',
        expenseDate: today,
        categoryId: 'cat-1',
        categoryName: 'Belanja Bahan',
        amount: 75000,
        description: 'Sayur pagi',
        createdAt: today,
      ),
    ],
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required String role,
  required Set<String> permissions,
  required _FakeRekapRepository repository,
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  StoreAccessNotifier Function()? accessNotifier,
  bool settle = true,
  CashRegisterStatus? registerStatus,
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
      rekapKasRepositoryProvider.overrideWithValue(repository),
      if (registerStatus != null)
        cashRegisterStatusProvider.overrideWithValue(registerStatus),
      storeAccessProvider.overrideWith(
        accessNotifier ?? () => _AccessNotifier(role, permissions),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (accessNotifier == null) {
    await container.read(storeAccessProvider.future);
  }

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
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return container;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final canViewReports in [true, false]) {
    testWidgets(
      'Rekap Kas tidak menulis laci orang lain, laporan=$canViewReports',
      (tester) async {
        await _pump(
          tester,
          role: canViewReports ? StoreRole.owner : StoreRole.cashier,
          permissions: {
            Perm.expensesRecord,
            Perm.shiftCashMovement,
            if (canViewReports) Perm.reportsView,
          },
          repository: _FakeRekapRepository(summary: _summary()),
          registerStatus: const CashRegisterStatus(
            CashRegisterMode.openByOther,
            openerName: 'Nina',
          ),
        );
        expect(
          find.textContaining('Laci masih dibuka oleh Nina'),
          findsOneWidget,
        );
        expect(find.text('Sayur pagi'), findsOneWidget);
        expect(find.text('Kas masuk'), findsNothing);
        expect(find.text('Kas keluar'), findsNothing);
        final add = find.widgetWithText(FilledButton, 'Catat Pengeluaran');
        if (canViewReports) {
          expect(add, findsNothing);
        } else {
          expect(tester.widget<FilledButton>(add).onPressed, isNull);
        }
      },
    );
  }

  testWidgets(
    'Kasir memakai mode ringkas tanpa menyentuh dailySummaryProvider',
    (tester) async {
      final repository = _FakeRekapRepository(
        summary: _summary(),
        summaryError: Exception('42501: permission denied'),
      );
      await _pump(
        tester,
        role: StoreRole.cashier,
        permissions: {Perm.expensesRecord},
        repository: repository,
      );

      expect(find.text('Pengeluaran Saya Hari Ini'), findsOneWidget);
      expect(find.text('Sayur pagi'), findsOneWidget);
      expect(find.text('Catat Pengeluaran'), findsOneWidget);

      expect(repository.summaryCalls, 0);
      expect(repository.expenseCalls, 1);
      expect(find.text('TOTAL PENGELUARAN'), findsNothing);
      expect(find.text('Pengeluaran Operasional'), findsNothing);
      expect(find.byTooltip('Kelola Kategori'), findsNothing);
      expect(find.byTooltip('Riwayat Harian'), findsNothing);
      expect(find.byTooltip('Hari Sebelumnya'), findsNothing);
      expect(find.byTooltip('Hapus Pengeluaran'), findsNothing);
      expect(find.byType(Dismissible), findsNothing);
    },
  );

  testWidgets('Owner tetap memakai layar penuh', (tester) async {
    final repository = _FakeRekapRepository(summary: _summary());
    await _pump(
      tester,
      role: StoreRole.owner,
      permissions: {Perm.reportsView, Perm.expensesRecord, Perm.expensesManage},
      repository: repository,
    );

    expect(find.text('TOTAL PENGELUARAN'), findsOneWidget);
    expect(find.text('Pengeluaran Operasional'), findsOneWidget);
    expect(find.byTooltip('Kelola Kategori'), findsOneWidget);
    expect(find.byTooltip('Riwayat Harian'), findsOneWidget);
    expect(find.byTooltip('Hari Sebelumnya'), findsOneWidget);
    expect(find.byTooltip('Hapus Pengeluaran'), findsOneWidget);
    expect(find.text('Pengeluaran Saya Hari Ini'), findsNothing);
    expect(repository.summaryCalls, greaterThan(0));
  });

  testWidgets('Manajer tetap memakai layar penuh', (tester) async {
    final repository = _FakeRekapRepository(summary: _summary());
    await _pump(
      tester,
      role: StoreRole.manager,
      permissions: {Perm.reportsView, Perm.expensesRecord, Perm.expensesManage},
      repository: repository,
    );

    expect(find.text('TOTAL PENGELUARAN'), findsOneWidget);
    expect(find.byTooltip('Kelola Kategori'), findsOneWidget);
    expect(find.byTooltip('Riwayat Harian'), findsOneWidget);
  });

  testWidgets('mode penuh tanpa expenses.manage menyembunyikan hapus', (
    tester,
  ) async {
    final repository = _FakeRekapRepository(summary: _summary());
    await _pump(
      tester,
      role: StoreRole.manager,
      permissions: {Perm.reportsView, Perm.expensesRecord},
      repository: repository,
    );

    expect(find.text('TOTAL PENGELUARAN'), findsOneWidget);
    expect(find.byTooltip('Hapus Pengeluaran'), findsNothing);
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('mode ringkas yang gagal memuat menampilkan tombol coba lagi', (
    tester,
  ) async {
    final repository = _FakeRekapRepository(
      summary: _summary(),
      expenseError: Exception('42501: permission denied'),
    );
    await _pump(
      tester,
      role: StoreRole.cashier,
      permissions: {Perm.expensesRecord},
      repository: repository,
    );

    expect(find.text('Gagal Memuat Pengeluaran'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(find.text('Sayur pagi'), findsNothing);
    expect(repository.summaryCalls, 0);
  });

  testWidgets('akses yang belum termuat menampilkan loading, bukan penolakan', (
    tester,
  ) async {
    final gate = Completer<StoreAccess>();
    await _pump(
      tester,
      role: StoreRole.cashier,
      permissions: const {},
      repository: _FakeRekapRepository(summary: _summary()),
      accessNotifier: () => _PendingAccessNotifier(gate),
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Memuat izin akses'), findsOneWidget);
    expect(find.text('Anda tidak memiliki akses Rekap Kas.'), findsNothing);
  });

  testWidgets('akses yang gagal dimuat menawarkan coba lagi', (tester) async {
    final notifier = _FailingAccessNotifier();
    await _pump(
      tester,
      role: StoreRole.cashier,
      permissions: const {},
      repository: _FakeRekapRepository(summary: _summary()),
      accessNotifier: () => notifier,
    );

    expect(
      find.textContaining('Izin akses belum dapat dimuat'),
      findsOneWidget,
    );
    expect(find.text('Anda tidak memiliki akses Rekap Kas.'), findsNothing);

    await tester.tap(find.text('Coba lagi'));
    await tester.pump();
    expect(notifier.refreshCalls, 1);
  });

  testWidgets('akses tanpa izin Rekap Kas tetap menyebut penolakan', (
    tester,
  ) async {
    await _pump(
      tester,
      role: StoreRole.staff,
      permissions: {Perm.inventoryView},
      repository: _FakeRekapRepository(summary: _summary()),
    );

    expect(find.text('Anda tidak memiliki akses Rekap Kas.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final size in [const Size(360, 800), const Size(1280, 800)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('mode ringkas tanpa overflow ${size.width.toInt()}x'
          '${size.height.toInt()} scale $scale', (tester) async {
        await _pump(
          tester,
          role: StoreRole.cashier,
          permissions: {Perm.expensesRecord},
          repository: _FakeRekapRepository(summary: _summary()),
          size: size,
          textScale: scale,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Pengeluaran Saya Hari Ini'), findsOneWidget);
        expect(find.text('Catat Pengeluaran'), findsOneWidget);
      });
    }
  }
}
