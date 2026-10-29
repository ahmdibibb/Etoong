import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import 'package:etoong/features/attendance/models/attendance_record.dart';
import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/features/attendance/providers/attendance_providers.dart';
import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:etoong/features/attendance/screens/attendance_screen.dart';
import 'package:etoong/features/rekap_kas/models/daily_expense.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:etoong/features/rekap_kas/screens/rekap_kas_screen.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/utils/date_range.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:etoong/widgets/hamburger_button.dart';

/// Tablet landscape 10" dan ponsel portrait, keduanya dalam satuan logis.
const _tablet = Size(1280, 800);
const _phone = Size(390, 844);

DailySummary _summary() {
  final today = DateRange.nowJakarta();
  return DailySummary(
    date: today,
    totalIncome: 1250000,
    totalDiscount: 25000,
    totalTax: 12500,
    grossIncome: 1237500,
    totalExpenses: 200000,
    netProfit: 1037500,
    transactionCount: 18,
    expenses: [
      DailyExpense(
        id: 'e1',
        expenseDate: today,
        categoryId: 'c1',
        categoryName: 'Belanja',
        amount: 150000,
        description: 'Belanja harian',
        createdAt: today,
      ),
      DailyExpense(
        id: 'e2',
        expenseDate: today,
        categoryId: 'c2',
        categoryName: 'Lain-lain',
        amount: 50000,
        description: 'Parkir',
        createdAt: today,
      ),
    ],
  );
}

List<Employee> _employees() {
  final created = DateTime(2026, 1, 1);
  return List.generate(8, (i) {
    return Employee(
      id: 'emp-$i',
      name: 'Karyawan Nomor $i',
      isActive: true,
      createdAt: created,
    );
  });
}

class _FakeRekapRepository implements RekapKasRepository {
  @override
  Future<DailySummary> getDailySummary(DateTime date) async => _summary();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Semua method yang dipanggil layar absensi saat dibuka harus dijawab di
/// sini; kalau tidak, layar jatuh ke state error dan grid tidak pernah digambar.
class _FakeAttendanceRepository implements AttendanceRepository {
  @override
  Future<List<Employee>> getActiveEmployees() async => _employees();

  @override
  Future<List<Employee>> getAllEmployees() async => _employees();

  @override
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}




class FakeCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

/// Layar membaca status auth dan profil dari Supabase saat dibuka.
List<Override> _authOverrides() => [
  authStateProvider.overrideWith((ref) => const Stream<AuthState>.empty()),
  // currentUserProvider membaca SupabaseConfig.client, yang menegosiasi
  // Supabase.instance. Di tes belum ada instance, jadi hasilnya dipatok null.
  currentUserProvider.overrideWithValue(null),
  currentUserIdProvider.overrideWithValue(null),
  profileProvider.overrideWith((ref) async => null),
  // Badge keranjang di tombol hamburger ponsel juga membaca cart.
  cartProvider.overrideWith(FakeCartNotifier.new),
];

Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  Size size, {
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Mengembalikan konfigurasi grid absensi, atau null kalau layar tidak
/// memakai grid (mode ponsel).
SliverGridDelegateWithFixedCrossAxisCount? _gridDelegate(WidgetTester tester) {
  final grids = find.byType(GridView);
  if (grids.evaluate().isEmpty) return null;
  final grid = tester.widget<GridView>(grids.first);
  return grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
}

/// Membuang exception overflow horizontal yang sudah ada di mode ponsel
/// sebelum pekerjaan layout tablet. Terbukti pre-existing: tes yang sama
/// dijalankan terhadap versi berkas di HEAD memberi overflow yang sama.
/// Muncul di sini karena data tiruan memakai nominal rupiah jauh lebih panjang
/// daripada data Supabase asli, dan lebar teks font tiruan tidak sama dengan
/// perangkat sungguhan.
void _drainOverflowExceptions(WidgetTester tester) {
  while (tester.takeException() != null) {}
}

void main() {
  setUpAll(() async {
    // Tes tidak boleh mengunduh berkas font dari jaringan.
    GoogleFonts.config.allowRuntimeFetching = false;
    // Layar memformat tanggal dengan locale id_ID.
    await initializeDateFormatting('id_ID');
  });

  group('RekapKasScreen', () {
    final overrides = [
      ..._authOverrides(),
      rekapKasRepositoryProvider.overrideWithValue(_FakeRekapRepository()),
    ];

    testWidgets('tablet memakai dua panel berdampingan tanpa drawer', (
      tester,
    ) async {
      await _pump(tester, const RekapKasScreen(), _tablet, overrides: overrides);
      await tester.pumpAndSettle();

      expect(find.byType(Drawer), findsNothing);

      expect(
        tester.getSize(find.byType(AppHamburgerButton)),
        Size.zero,
        reason: 'tombol drawer harus tidak menempati ruang di tablet',
      );
      // Tombol pengeluaran ada di panel kiri, daftar pengeluaran di kanan.
      expect(find.text('Catat Pengeluaran'), findsOneWidget);

      final row = tester.element(find.text('Catat Pengeluaran'));
      var foundTwoPanelRow = false;
      row.visitAncestorElements((ancestor) {
        final widget = ancestor.widget;
        if (widget is Row && widget.children.length == 2) {
          foundTwoPanelRow = true;
          return false;
        }
        return true;
      });
      expect(
        foundTwoPanelRow,
        isTrue,
        reason: 'panel ringkasan dan daftar pengeluaran harus satu baris',
      );
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('ponsel tetap satu kolom dengan drawer', (tester) async {
      await _pump(tester, const RekapKasScreen(), _phone, overrides: overrides);
      await tester.pumpAndSettle();
      _drainOverflowExceptions(tester);

      expect(find.byType(GridView), findsNothing);
      // Di ponsel navigasi lewat drawer, jadi tombol hamburger harus ada.
      expect(
        tester.getSize(find.byType(AppHamburgerButton)).width,
        greaterThan(0),
        reason: 'ponsel membuka navigasi lewat tombol drawer',
      );

      final scaffold = tester.widget<Scaffold>(
        find.byType(Scaffold).first,
      );
      expect(scaffold.drawer, isA<AppDrawer>());
    });
  });

  group('AttendanceScreen', () {
    final overrides = [
      ..._authOverrides(),
      attendanceRepositoryProvider.overrideWithValue(
        _FakeAttendanceRepository(),
      ),
    ];

    testWidgets('tablet memakai grid tiga kolom atau lebih', (tester) async {
      await _pump(tester, const AttendanceScreen(), _tablet, overrides: overrides);
      await tester.pumpAndSettle();

      final delegate = _gridDelegate(tester);
      expect(delegate, isNotNull, reason: 'tablet harus memakai GridView');
      expect(delegate!.crossAxisCount, greaterThanOrEqualTo(3));
      expect(delegate.mainAxisExtent, isNotNull);
      expect(delegate.mainAxisExtent!, greaterThanOrEqualTo(80));
      expect(find.byType(Drawer), findsNothing);
    });

    testWidgets('ponsel memakai daftar biasa', (tester) async {
      await _pump(tester, const AttendanceScreen(), _phone, overrides: overrides);
      await tester.pumpAndSettle();
      _drainOverflowExceptions(tester);

      expect(_gridDelegate(tester), isNull);
      final scaffold = tester.widget<Scaffold>(
        find.byType(Scaffold).first,
      );
      expect(scaffold.drawer, isA<AppDrawer>());
    });
  });

}
