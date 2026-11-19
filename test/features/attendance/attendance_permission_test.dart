import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/attendance/models/attendance_record.dart';
import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/features/attendance/providers/attendance_providers.dart';
import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:etoong/features/attendance/screens/attendance_screen.dart';
import 'package:etoong/features/attendance/screens/manage_employees_screen.dart';
import 'package:etoong/features/attendance/widgets/edit_employee_sheet.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.permissions);

  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: StoreRole.staff, permissions: permissions);
}

class _FakeAttendanceRepository implements AttendanceRepository {
  _FakeAttendanceRepository({this.employees = const []});

  final List<Employee> employees;

  @override
  Future<List<Employee>> getActiveEmployees() async => employees;

  @override
  Future<List<Employee>> getAllEmployees() async => employees;

  @override
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _employee = Employee(
  id: 'emp-1',
  name: 'Budi',
  isActive: true,
  createdAt: DateTime.utc(2026, 1, 1),
);

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required Set<String> permissions,
  List<Employee> employees = const [],
}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(null),
      currentUserIdProvider.overrideWithValue(null),
      storeAccessProvider.overrideWith(() => _AccessNotifier(permissions)),
      attendanceRepositoryProvider.overrideWithValue(
        _FakeAttendanceRepository(employees: employees),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(key: UniqueKey(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('tombol Rekap dan Kelola mengikuti izin masing-masing', (
    tester,
  ) async {
    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceClock},
      employees: [_employee],
    );

    expect(find.byTooltip('Rekap Absensi'), findsNothing);
    expect(find.byTooltip('Kelola Karyawan'), findsNothing);

    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceClock, Perm.attendanceReport},
      employees: [_employee],
    );
    expect(find.byTooltip('Rekap Absensi'), findsOneWidget);
    expect(find.byTooltip('Kelola Karyawan'), findsNothing);

    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceClock, Perm.attendanceManage},
      employees: [_employee],
    );
    expect(find.byTooltip('Rekap Absensi'), findsNothing);
    expect(find.byTooltip('Kelola Karyawan'), findsNothing);

    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceClock, Perm.staffManage},
      employees: [_employee],
    );
    expect(find.byTooltip('Kelola Karyawan'), findsOneWidget);
  });

  testWidgets('clock membuka sheet absensi, tanpa clock menolak', (
    tester,
  ) async {
    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceView, Perm.attendanceClock},
      employees: [_employee],
    );
    await tester.tap(find.text('Budi'));
    await tester.pumpAndSettle();
    expect(find.text('Ketik PIN untuk konfirmasi jam masuk'), findsOneWidget);

    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceView},
      employees: [_employee],
    );
    await tester.tap(find.text('Budi'));
    await tester.pumpAndSettle();
    expect(find.text('Ketik PIN untuk konfirmasi jam masuk'), findsNothing);
    expect(
      find.text('Anda tidak memiliki izin mencatat absensi.'),
      findsOneWidget,
    );
  });

  testWidgets('CTA empty-state karyawan memakai staff.manage', (tester) async {
    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceView, Perm.staffManage},
    );
    expect(find.text('Tambah Karyawan Baru'), findsOneWidget);

    await _pump(
      tester,
      const AttendanceScreen(),
      permissions: {Perm.attendanceView, Perm.attendanceManage},
    );
    expect(find.text('Tambah Karyawan Baru'), findsNothing);
  });

  testWidgets('FAB Kelola Karyawan memakai staff.manage', (tester) async {
    await _pump(
      tester,
      const ManageEmployeesScreen(),
      permissions: {Perm.staffManage},
      employees: [_employee],
    );
    expect(find.text('Tambah Karyawan'), findsOneWidget);

    await _pump(
      tester,
      const ManageEmployeesScreen(),
      permissions: {Perm.attendanceManage},
      employees: [_employee],
    );
    expect(find.text('Tambah Karyawan'), findsNothing);
  });

  testWidgets('sheet edit hanya merender aksi yang diizinkan', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: EditEmployeeSheet(employee: _employee, onUpdated: () {}),
      ),
      permissions: {Perm.staffManage},
    );
    expect(find.text('Cabang Absensi'), findsOneWidget);
    expect(find.text('Reset PIN'), findsOneWidget);
    expect(find.text('Simpan'), findsNothing);
    expect(find.text('Nonaktifkan'), findsNothing);

    await _pump(
      tester,
      Scaffold(
        body: EditEmployeeSheet(employee: _employee, onUpdated: () {}),
      ),
      permissions: {Perm.attendanceManage},
    );
    expect(find.text('Simpan'), findsOneWidget);
    expect(find.text('Nonaktifkan'), findsOneWidget);
    expect(find.text('Cabang Absensi'), findsNothing);
    expect(find.text('Reset PIN'), findsNothing);
  });
}
