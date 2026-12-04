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
import 'package:etoong/models/store_member.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/providers/rbac_provider.dart';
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
import 'package:etoong/widgets/hamburger_button.dart';

/// Tablet landscape 10", ponsel umum, dan ponsel sempit — semuanya dalam
/// satuan logis.
const _tablet = Size(1280, 800);
const _tabletPortrait = Size(800, 1280);
const _phone = Size(390, 844);
const _phoneLandscape = Size(844, 390);
const _smallPhone = Size(360, 800);

/// Ukuran teks yang wajib tetap rapi: 1.0 (default), 1.3 (aksesibilitas
/// ringan), dan 2.0 (batas maksimum yang umum dipakai pengguna lanjut usia).
const _textScales = <double>[1.0, 1.5, 2.0];

/// Nominal sengaja dibuat panjang (puluhan juta) supaya baris ringkasan kas
/// benar-benar diuji terhadap lebar sempit, bukan hanya nominal pendek yang
/// kebetulan muat.
DailySummary _summary() {
  final today = DateRange.nowJakarta();
  return DailySummary(
    date: today,
    totalIncome: 12500000,
    totalDiscount: 250000,
    totalTax: 125000,
    grossIncome: 12375000,
    totalExpenses: 2000000,
    netProfit: 10375000,
    transactionCount: 180,
    drawerExpenses: 1500000,
    nonDrawerExpenses: 500000,
    cashRemaining: 11000000,
    expenses: [
      DailyExpense(
        id: 'e1',
        expenseDate: today,
        categoryId: 'c1',
        categoryName: 'Belanja Bahan Baku Harian',
        amount: 1500000,
        description: 'Belanja harian pasar induk',
        createdAt: today,
        fundSource: 'drawer',
        fundSourceNote: 'kas depan',
        shiftId: 'sh1',
      ),
      DailyExpense(
        id: 'e2',
        expenseDate: today,
        categoryId: 'c2',
        categoryName: 'Lain-lain',
        amount: 500000,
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
      name: 'Karyawan Dengan Nama Cukup Panjang $i',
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

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

List<Override> _ownerAccess() => [
  storeAccessProvider.overrideWith(
    () => _AccessNotifier(
      StoreRole.owner,
      Perm.rolePermissions[StoreRole.owner]!.toSet(),
    ),
  ),
];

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
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Gagal bila ada satu pun overflow (horizontal maupun vertikal) yang
/// dilaporkan selama layout. Dipakai untuk semua ukuran dan text scale.
void _expectNoOverflow(WidgetTester tester, String context) {
  final errors = <Object>[];
  while (true) {
    final error = tester.takeException();
    if (error == null) break;
    errors.add(error);
  }
  expect(
    errors,
    isEmpty,
    reason: '$context menghasilkan overflow:\n${errors.join('\n---\n')}',
  );
}

/// Mengembalikan konfigurasi grid absensi, atau null kalau layar tidak
/// memakai grid (mode ponsel).
SliverGridDelegateWithFixedCrossAxisCount? _gridDelegate(WidgetTester tester) {
  final grids = find.byType(GridView);
  if (grids.evaluate().isEmpty) return null;
  final grid = tester.widget<GridView>(grids.first);
  return grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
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
      ..._ownerAccess(),
      rekapKasRepositoryProvider.overrideWithValue(_FakeRekapRepository()),
    ];

    testWidgets('tablet memakai dua panel berdampingan dengan tombol menu', (
      tester,
    ) async {
      await _pump(
        tester,
        const RekapKasScreen(),
        _tablet,
        overrides: overrides,
      );
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'RekapKasScreen tablet');

      // Drawer tertutup sampai tombol menu ditekan; navigasi tablet kini lewat
      // drawer yang sama dengan ponsel, bukan rail permanen.
      expect(find.byType(Drawer), findsNothing);

      expect(
        find.byType(AppHamburgerButton),
        findsNothing,
        reason: 'tablet memakai menu samping permanen tanpa hamburger per layar',
      );
      // DS-3c (3c-3): tombol Catat Pengeluaran tablet berada di header AppPage,
      // sedangkan panel ringkasan dan panel daftar pengeluaran berada dalam satu baris.
      expect(find.text('Catat Pengeluaran'), findsOneWidget);

      Row? twoPanelRowFor(Finder finder) {
        Row? matched;
        tester.element(finder).visitAncestorElements((ancestor) {
          final widget = ancestor.widget;
          if (widget is Row && widget.children.length == 2) {
            matched = widget;
            return false;
          }
          return true;
        });
        return matched;
      }

      final leftPanelRow = twoPanelRowFor(find.text('TOTAL PENGELUARAN'));
      final rightPanelRow = twoPanelRowFor(
        find.text('Pengeluaran Operasional'),
      );
      expect(
        leftPanelRow,
        isNotNull,
        reason: 'panel ringkasan dan daftar pengeluaran harus satu baris',
      );
      expect(identical(leftPanelRow, rightPanelRow), isTrue);
      expect(find.byType(GridView), findsNothing);
      expect(find.text('kas depan'), findsOneWidget);
    });

    testWidgets('ponsel tetap satu kolom dengan drawer', (tester) async {
      await _pump(tester, const RekapKasScreen(), _phone, overrides: overrides);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'RekapKasScreen ponsel');

      expect(find.byType(GridView), findsNothing);
      // Di ponsel navigasi lewat drawer, jadi tombol hamburger harus ada.
      expect(
        tester.getSize(find.byType(AppHamburgerButton)).width,
        greaterThan(0),
        reason: 'ponsel membuka navigasi lewat tombol drawer',
      );

      // Kepemilikan drawer dipindahkan terpusat ke MainShell (F1-1c) agar tidak ganda.
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.drawer, isNull);
    });

    // Kombinasi ukuran x text scale: setiap kombinasi harus benar-benar bebas
    // overflow. Sebelumnya tes ini membuang exception overflow; sekarang
    // exception apa pun menggagalkan tes.
    for (final size in [
      _phone,
      _phoneLandscape,
      _smallPhone,
      _tabletPortrait,
      _tablet,
    ]) {
      for (final scale in _textScales) {
        testWidgets(
          'tanpa overflow ${size.width.toInt()}x${size.height.toInt()} '
          'text scale $scale',
          (tester) async {
            await _pump(
              tester,
              const RekapKasScreen(),
              size,
              overrides: overrides,
              textScale: scale,
            );
            await tester.pumpAndSettle();
            _expectNoOverflow(
              tester,
              'RekapKasScreen ${size.width.toInt()}x${size.height.toInt()} '
              'text scale $scale',
            );

            expect(find.text('TOTAL PENGELUARAN'), findsOneWidget);
            expect(find.text('SISA KAS TUNAI'), findsNothing);
            expect(find.text('Hasil operasional'), findsNothing);
            expect(find.text('Penjualan Subtotal'), findsNothing);

            // Header daftar pengeluaran bisa berada di bawah lipatan pada
            // text scale 2.0 (ListView malas membangun anaknya). Gulir dulu
            // supaya assertion ini menguji keberadaan, bukan posisi viewport.
            final expenseHeader = find.text('Pengeluaran Operasional');
            if (expenseHeader.evaluate().isEmpty) {
              await tester.scrollUntilVisible(
                expenseHeader,
                200,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.pumpAndSettle();
              // Anak ListView yang baru dibangun setelah menggulir juga wajib
              // bebas overflow, jadi periksa ulang.
              _expectNoOverflow(
                tester,
                'RekapKasScreen ${size.width.toInt()}x${size.height.toInt()} '
                'text scale $scale setelah menggulir',
              );
            }
            expect(expenseHeader, findsOneWidget);

            // Badge sumber dana membedakan uang laci dari di luar laci.
            for (final label in ['Uang laci', 'Di luar laci']) {
              final badge = find.text(label);
              if (badge.evaluate().isEmpty) {
                await tester.scrollUntilVisible(
                  badge,
                  200,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.pumpAndSettle();
              }
              expect(badge, findsWidgets);
            }
          },
        );
      }
    }
  });

  group('AttendanceScreen', () {
    final overrides = [
      ..._authOverrides(),
      attendanceRepositoryProvider.overrideWithValue(
        _FakeAttendanceRepository(),
      ),
    ];

    testWidgets('tablet memakai grid tiga kolom atau lebih', (tester) async {
      await _pump(
        tester,
        const AttendanceScreen(),
        _tablet,
        overrides: overrides,
      );
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'AttendanceScreen tablet');

      final delegate = _gridDelegate(tester);
      expect(delegate, isNotNull, reason: 'tablet harus memakai GridView');
      expect(delegate!.crossAxisCount, greaterThanOrEqualTo(3));
      expect(delegate.mainAxisExtent, isNotNull);
      expect(delegate.mainAxisExtent!, greaterThanOrEqualTo(80));
      expect(find.byType(Drawer), findsNothing);
    });

    testWidgets('ponsel memakai daftar biasa', (tester) async {
      await _pump(
        tester,
        const AttendanceScreen(),
        _phone,
        overrides: overrides,
      );
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'AttendanceScreen ponsel');

      expect(_gridDelegate(tester), isNull);
      // Kepemilikan drawer dipindahkan terpusat ke MainShell (F1-1c) agar tidak ganda.
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.drawer, isNull);
    });

    for (final size in [_phone, _smallPhone, _tablet]) {
      for (final scale in _textScales) {
        testWidgets(
          'tanpa overflow ${size.width.toInt()}x${size.height.toInt()} '
          'text scale $scale',
          (tester) async {
            await _pump(
              tester,
              const AttendanceScreen(),
              size,
              overrides: overrides,
              textScale: scale,
            );
            await tester.pumpAndSettle();
            _expectNoOverflow(
              tester,
              'AttendanceScreen ${size.width.toInt()}x${size.height.toInt()} '
              'text scale $scale',
            );

            expect(find.text('RINGKASAN KEHADIRAN HARI INI'), findsOneWidget);
            expect(find.text('Daftar Karyawan'), findsOneWidget);
          },
        );
      }
    }

    testWidgets('sel grid ikut meninggi saat text scale diperbesar', (
      tester,
    ) async {
      await _pump(
        tester,
        const AttendanceScreen(),
        _tablet,
        overrides: overrides,
      );
      await tester.pumpAndSettle();
      final normal = _gridDelegate(tester)!.mainAxisExtent!;

      await _pump(
        tester,
        const AttendanceScreen(),
        _tablet,
        overrides: overrides,
        textScale: 2.0,
      );
      await tester.pumpAndSettle();
      final scaled = _gridDelegate(tester)!.mainAxisExtent!;

      expect(
        scaled,
        greaterThan(normal),
        reason: 'tinggi sel harus tumbuh agar nama+status+tombol tidak meluber',
      );
    });
  });
}
