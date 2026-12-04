import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/attendance/models/attendance_record.dart';
import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/features/attendance/providers/attendance_providers.dart';
import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:etoong/features/attendance/screens/attendance_screen.dart';
import 'package:etoong/features/attendance/screens/daily_recap_screen.dart';
import 'package:etoong/features/attendance/widgets/attendance_clock_sheet.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/widgets/app_badge.dart';
import 'package:etoong/widgets/app_kpi_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: StoreRole.owner,
    permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
  );
}

class _LongAttendanceRepo implements AttendanceRepository {
  _LongAttendanceRepo({required this.employees, required this.records});

  final List<Employee> employees;
  final Map<String, AttendanceRecord> records;

  @override
  Future<List<Employee>> getActiveEmployees() async => employees;

  @override
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async =>
      records[employeeId];

  @override
  Future<List<AttendanceRecord>> getDailyAttendance(DateTime date) async =>
      records.values.toList(growable: false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Employee> _fixtureEmployees() => [
  Employee(
    id: 'emp-1',
    storeId: 'outlet',
    name: 'Ratna Dewi Puspitasari Kusumawardani',
    isActive: true,
    createdAt: DateTime(2026),
  ),
  Employee(
    id: 'emp-2',
    storeId: 'outlet',
    name: 'Muhammad Abdurrahman Wahyudianto',
    isActive: true,
    createdAt: DateTime(2026),
  ),
  Employee(
    id: 'emp-3',
    storeId: 'outlet',
    name: 'Siti Nurhaliza Prameswari Ningrum',
    isActive: true,
    createdAt: DateTime(2026),
  ),
];

Map<String, AttendanceRecord> _fixtureRecords() {
  final now = DateTime.now();
  final date = DateTime(now.year, now.month, now.day);
  return {
    'emp-2': AttendanceRecord(
      id: 'rec-2',
      employeeId: 'emp-2',
      clockIn: date.add(const Duration(hours: 8)),
      createdAt: date,
      date: date,
    ),
    'emp-3': AttendanceRecord(
      id: 'rec-3',
      employeeId: 'emp-3',
      clockIn: date.add(const Duration(hours: 8)),
      clockOut: date.add(const Duration(hours: 16, minutes: 15)),
      createdAt: date,
      date: date,
    ),
  };
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('DS-3b AttendanceScreen', () {
    for (final size in [
      const Size(360, 800),
      const Size(393, 851),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets(
          'grid/list responsif tanpa elipsis & overflow $size skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final employees = _fixtureEmployees();
            final repo = _LongAttendanceRepo(
              employees: employees,
              records: _fixtureRecords(),
            );

            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  currentUserProvider.overrideWithValue(null),
                  currentUserIdProvider.overrideWithValue(null),
                  storeAccessProvider.overrideWith(_FakeAccess.new),
                  attendanceRepositoryProvider.overrideWithValue(repo),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const AttendanceScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.byType(AppKpiStrip), findsOneWidget);
            expect(find.byType(FilterChip), findsNWidgets(4));

            // Tidak boleh ada kartu ringkasan gelap #0F172A.
            final darkCards = tester.widgetList<Container>(
              find.byType(Container),
            ).where((c) {
              final dec = c.decoration;
              return dec is BoxDecoration && dec.color == const Color(0xFF0F172A);
            });
            expect(darkCards, isEmpty);

            // Verifikasi jumlah kolom grid adaptif: HP tanpa grid (1 kolom), tablet 1-3 kolom, tidak pernah 4.
            final grids = find.byType(GridView);
            if (size.width < 600) {
              expect(grids, findsNothing);
            } else {
              expect(grids, findsOneWidget);
              final grid = tester.widget<GridView>(grids.first);
              final delegate =
                  grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
              expect(delegate.crossAxisCount, inInclusiveRange(1, 3));
              if (scale == 1.0 && size.width >= 1200) {
                expect(delegate.crossAxisCount, 3);
              }
            }

            // Nama karyawan dan status panjang tidak boleh terpotong elipsis.
            for (final emp in employees) {
              final nameWidget = tester.widget<Text>(find.text(emp.name));
              expect(nameWidget.overflow, isNot(TextOverflow.ellipsis));
            }
            for (final statusFinder in [
              find.text('Belum absen hari ini'),
              find.textContaining('Sedang Bekerja'),
              find.textContaining('Pulang •'),
            ]) {
              final statusText = tester.widget<Text>(statusFinder);
              expect(statusText.overflow, isNot(TextOverflow.ellipsis));
            }

            // Tombol Absen Masuk & Absen Pulang utuh (>= 48 dp, tanpa elipsis) & dapat ditekan.
            final clockInBtn = find.widgetWithText(
              FilledButton,
              'Absen Masuk',
            );
            final clockOutBtn = find.widgetWithText(
              OutlinedButton,
              'Absen Pulang',
            );
            expect(clockInBtn, findsOneWidget);
            expect(clockOutBtn, findsOneWidget);
            expect(tester.getSize(clockInBtn).height, greaterThanOrEqualTo(48));
            expect(
              tester.getSize(clockOutBtn).height,
              greaterThanOrEqualTo(48),
            );
          },
        );
      }
    }

    testWidgets('menekan tombol Absen Masuk membuka AttendanceClockSheet', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = _LongAttendanceRepo(
        employees: _fixtureEmployees(),
        records: _fixtureRecords(),
      );

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            currentUserProvider.overrideWithValue(null),
            currentUserIdProvider.overrideWithValue(null),
            storeAccessProvider.overrideWith(_FakeAccess.new),
            attendanceRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AttendanceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final clockInBtn = find.widgetWithText(FilledButton, 'Absen Masuk');
      await tester.ensureVisible(clockInBtn);
      await tester.pumpAndSettle();
      await tester.tap(clockInBtn);
      await tester.pumpAndSettle();

      expect(find.byType(AttendanceClockSheet), findsOneWidget);
      expect(find.text('Ketik PIN untuk konfirmasi jam masuk'), findsOneWidget);
    });
  });

  group('DS-3b DailyRecapScreen', () {
    for (final size in [
      const Size(360, 800),
      const Size(393, 851),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets(
          'DailyRecapScreen memakai AppKpiStrip & AppBadge tanpa overflow $size skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final repo = _LongAttendanceRepo(
              employees: _fixtureEmployees(),
              records: _fixtureRecords(),
            );

            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  currentUserProvider.overrideWithValue(null),
                  currentUserIdProvider.overrideWithValue(null),
                  storeAccessProvider.overrideWith(_FakeAccess.new),
                  attendanceRepositoryProvider.overrideWithValue(repo),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const DailyRecapScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.byType(AppKpiStrip), findsOneWidget);
            expect(
              find.byType(AppBadge),
              findsAtLeastNWidgets(scale == 1.0 ? 3 : 1),
            );
            if (scale > 1.0) {
              await tester.drag(
                find.byType(Scrollable).first,
                const Offset(0, -500),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expect(find.byType(AppBadge), findsAtLeastNWidgets(1));
            }
          },
        );
      }
    }
  });
}
