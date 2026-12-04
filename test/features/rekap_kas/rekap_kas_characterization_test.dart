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

/// Tanggal arsip yang jauh di masa lalu supaya mode "hari ini" dan mode
/// "arsip" bisa diuji tanpa bergantung pada jam dinding.
final _archivedDate = DateTime(2026, 1, 15);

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

class _FakeRekapRepository implements RekapKasRepository {
  _FakeRekapRepository({this.summary, this.summaryError});

  final DailySummary? summary;
  final Object? summaryError;

  final deleted = <({String id, DateTime expenseDate})>[];
  int summaryCalls = 0;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async {
    summaryCalls++;
    if (summaryError != null) throw summaryError!;
    return summary!;
  }

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async =>
      summary?.expenses ?? const [];

  @override
  Future<void> deleteExpense(String id, DateTime expenseDate) async {
    deleted.add((id: id, expenseDate: expenseDate));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DailyExpense _expense({
  required String id,
  required String categoryName,
  required int amount,
  String? description,
  String fundSource = 'drawer',
  String? fundSourceNote,
  String? categoryIcon,
  DateTime? date,
}) {
  final expenseDate = date ?? _archivedDate;
  return DailyExpense(
    id: id,
    expenseDate: expenseDate,
    categoryId: 'cat-$id',
    categoryName: categoryName,
    categoryIcon: categoryIcon,
    amount: amount,
    description: description,
    createdAt: DateTime(
      expenseDate.year,
      expenseDate.month,
      expenseDate.day,
      9,
      30,
    ),
    fundSource: fundSource,
    fundSourceNote: fundSourceNote,
  );
}

DailySummary _summary({List<DailyExpense>? expenses, DateTime? date}) {
  return DailySummary(
    date: date ?? _archivedDate,
    totalIncome: 500000,
    grossIncome: 500000,
    totalExpenses: 75000,
    netProfit: 425000,
    transactionCount: 4,
    drawerExpenses: 75000,
    nonDrawerExpenses: 0,
    cashRemaining: 425000,
    expenses:
        expenses ??
        [
          _expense(
            id: 'exp-1',
            categoryName: 'Belanja Bahan',
            amount: 75000,
            description: 'Sayur pagi',
            fundSourceNote: 'Transfer BCA',
            categoryIcon: '🥬',
            date: date,
          ),
        ],
  );
}

/// Ringkasan untuk tanggal hari ini; `isLocked` dihitung dari tanggal
/// ringkasan, bukan dari tanggal terpilih.
DailySummary _todaySummary() {
  final today = DateRange.nowJakarta();
  return _summary(
    date: today,
    expenses: [
      _expense(
        id: 'exp-1',
        categoryName: 'Belanja Bahan',
        amount: 75000,
        description: 'Sayur pagi',
        fundSourceNote: 'Transfer BCA',
        categoryIcon: '🥬',
        date: today,
      ),
    ],
  );
}

class _Harness {
  _Harness(this.container, this.repository);

  final ProviderContainer container;
  final _FakeRekapRepository repository;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required _FakeRekapRepository repository,
  DateTime? selectedDate,
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  Set<String> permissions = const {
    Perm.reportsView,
    Perm.expensesRecord,
    Perm.expensesManage,
  },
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
      storeAccessProvider.overrideWith(
        () => _AccessNotifier(StoreRole.owner, permissions),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);

  if (selectedDate != null) {
    container.read(selectedDateProvider.notifier).select(selectedDate);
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
  await tester.pumpAndSettle();
  return _Harness(container, repository);
}

Finder _nextDayButton() =>
    find.widgetWithIcon(IconButton, Icons.chevron_right_rounded);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('navigasi tanggal', () {
    testWidgets('hari sebelumnya menggeser selectedDateProvider satu hari', (
      tester,
    ) async {
      final harness = await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: _archivedDate,
      );

      await tester.tap(find.byTooltip('Hari Sebelumnya'));
      await tester.pumpAndSettle();

      expect(
        harness.container.read(selectedDateProvider),
        DateTime(2026, 1, 14),
      );
    });

    testWidgets('hari berikutnya mati saat tanggal terpilih adalah hari ini', (
      tester,
    ) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: DateRange.nowJakarta(),
      );

      expect(tester.widget<IconButton>(_nextDayButton()).onPressed, isNull);
    });

    testWidgets('hari berikutnya aktif pada tanggal arsip', (tester) async {
      final harness = await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: _archivedDate,
      );

      expect(tester.widget<IconButton>(_nextDayButton()).onPressed, isNotNull);

      await tester.tap(_nextDayButton());
      await tester.pumpAndSettle();

      expect(
        harness.container.read(selectedDateProvider),
        DateTime(2026, 1, 16),
      );
    });

    testWidgets('mengetuk pil tanggal membuka pemilih tanggal', (tester) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: _archivedDate,
      );

      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await tester.pumpAndSettle();

      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(find.text('Pilih Tanggal Rekap Kas'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
    });
  });

  group('hapus pengeluaran', () {
    testWidgets('ikon hapus membuka dialog dan Batal tidak memanggil repo', (
      tester,
    ) async {
      final harness = await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _todaySummary()),
        selectedDate: DateRange.nowJakarta(),
      );

      await tester.tap(find.byTooltip('Hapus Pengeluaran'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus Pengeluaran?'), findsOneWidget);
      expect(
        find.text(
          'Yakin ingin menghapus catatan "Sayur pagi" sebesar Rp 75.000?',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(harness.repository.deleted, isEmpty);
      expect(find.text('Hapus Pengeluaran?'), findsNothing);
    });

    testWidgets('Konfirmasi memanggil deleteExpense tepat sekali', (
      tester,
    ) async {
      final harness = await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _todaySummary()),
        selectedDate: DateRange.nowJakarta(),
      );

      await tester.tap(find.byTooltip('Hapus Pengeluaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Hapus'));
      await tester.pumpAndSettle();

      expect(harness.repository.deleted, hasLength(1));
      expect(harness.repository.deleted.single.id, 'exp-1');
      expect(
        DateRange.isSameDay(
          harness.repository.deleted.single.expenseDate,
          DateRange.nowJakarta(),
        ),
        isTrue,
      );
      expect(find.text('Catatan pengeluaran berhasil dihapus'), findsOneWidget);
    });
  });

  group('angka ringkasan', () {
    testWidgets('kartu ringkasan menampilkan angka dan label yang sama', (
      tester,
    ) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: _archivedDate,
      );

      expect(find.text('TOTAL PENGELUARAN'), findsOneWidget);
      expect(find.text('Rp 75.000'), findsNWidgets(2));
      expect(find.text('Rp 0'), findsOneWidget);
      expect(find.text('1 pengeluaran tercatat'), findsOneWidget);
      expect(find.text('Uang laci'), findsNWidgets(2));
      expect(find.text('Di luar laci'), findsOneWidget);
      expect(find.text('1 Item'), findsOneWidget);
    });

    testWidgets('baris pengeluaran menampilkan pukul, badge, dan nominal', (
      tester,
    ) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: _archivedDate,
      );

      expect(find.text('Belanja Bahan'), findsOneWidget);
      expect(find.text('Sayur pagi'), findsOneWidget);
      expect(find.text('Transfer BCA'), findsOneWidget);
      expect(find.text('- Rp 75.000'), findsOneWidget);
      expect(find.textContaining('WIB'), findsOneWidget);
    });
  });

  group('empty, error, dan kunci arsip', () {
    testWidgets('empty state arsip memakai teks arsip', (tester) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary(expenses: const [])),
        selectedDate: _archivedDate,
      );

      expect(find.text('Belum Ada Pengeluaran'), findsOneWidget);
      expect(
        find.text(
          'Tidak ada catatan pengeluaran operasional pada tanggal ini.',
        ),
        findsOneWidget,
      );
      expect(find.text('Catat Pengeluaran Baru'), findsNothing);
      expect(find.text('0 Item'), findsOneWidget);
    });

    testWidgets('error ringkasan menampilkan judul, pesan, dan coba lagi', (
      tester,
    ) async {
      final repository = _FakeRekapRepository(
        summaryError: Exception('42501: permission denied'),
      );
      await _pump(tester, repository: repository, selectedDate: _archivedDate);

      expect(find.text('Gagal Memuat Rekap Kas'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(find.text('TOTAL PENGELUARAN'), findsNothing);

      final callsBefore = repository.summaryCalls;
      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();
      expect(repository.summaryCalls, greaterThan(callsBefore));
    });

    testWidgets('tanggal arsip menyembunyikan tambah dan hapus', (
      tester,
    ) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _summary()),
        selectedDate: _archivedDate,
      );

      expect(find.text('Arsip'), findsOneWidget);
      expect(find.text('Hapus Pengeluaran'), findsNothing);
      expect(find.byTooltip('Hapus Pengeluaran'), findsNothing);
      expect(find.text('Catat'), findsNothing);
      expect(find.text('Catat Pengeluaran'), findsNothing);
      expect(find.text('Catat Pengeluaran Baru'), findsNothing);
    });

    testWidgets('tanggal hari ini menampilkan tambah dan hapus', (
      tester,
    ) async {
      await _pump(
        tester,
        repository: _FakeRekapRepository(summary: _todaySummary()),
        selectedDate: DateRange.nowJakarta(),
      );

      expect(find.text('Hari Ini'), findsOneWidget);
      expect(find.byTooltip('Hapus Pengeluaran'), findsOneWidget);
      expect(find.text('Catat Pengeluaran'), findsOneWidget);
    });
  });
}
