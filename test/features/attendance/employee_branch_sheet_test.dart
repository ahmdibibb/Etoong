import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/features/attendance/models/employee_branch.dart';
import 'package:etoong/features/attendance/providers/attendance_providers.dart';
import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:etoong/features/attendance/widgets/employee_branch_sheet.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _phone = Size(390, 844);
const _tablet = Size(1024, 1366);

Employee _employee({String storeId = 'store-a'}) => Employee(
  id: 'employee-1',
  name: 'Budi Santoso',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  storeId: storeId,
  organizationId: 'organization-a',
);

List<Branch> _branches() => const [
  Branch(
    id: 'store-a',
    organizationId: 'organization-a',
    organizationName: 'Usaha Nusantara',
    name: 'Cabang Utama',
    inventoryEnabled: true,
    isActive: true,
    role: 'owner',
    isCurrent: true,
    canManage: true,
  ),
  Branch(
    id: 'store-b',
    organizationId: 'organization-a',
    organizationName: 'Usaha Nusantara',
    name: 'Cabang Barat',
    inventoryEnabled: true,
    isActive: true,
    role: 'owner',
    isCurrent: false,
    canManage: true,
  ),
];

class FakeBranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => _branches();
}

class FakeAttendanceRepository implements AttendanceRepository {
  FakeAttendanceRepository({this.branchB = false});

  bool branchB;
  int toggleCount = 0;
  Object? lastError;

  @override
  Future<List<EmployeeBranch>> getEmployeeBranches(String employeeId) async => [
    const EmployeeBranch(
      id: 'assignment-a',
      storeId: 'store-a',
      storeName: 'Cabang Utama',
      isActive: true,
    ),
    EmployeeBranch(
      id: 'assignment-b',
      storeId: 'store-b',
      storeName: 'Cabang Barat',
      isActive: branchB,
    ),
  ];

  @override
  Future<EmployeeBranch> setEmployeeBranch({
    required String employeeId,
    required String storeId,
    required bool isActive,
  }) async {
    toggleCount += 1;
    if (lastError case final error?) throw error;
    if (storeId == 'store-a' && !isActive) {
      throw Exception('Cabang utama karyawan tidak boleh dinonaktifkan');
    }
    branchB = isActive;
    return EmployeeBranch(
      id: 'assignment-b',
      storeId: storeId,
      storeName: 'Cabang Barat',
      isActive: isActive,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required FakeAttendanceRepository repository,
  VoidCallback? onUpdated,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        attendanceRepositoryProvider.overrideWithValue(repository),
        branchesProvider.overrideWith(FakeBranchesNotifier.new),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: EmployeeBranchSheet(
            employee: _employee(),
            onUpdated: onUpdated,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('menampilkan cabang dengan home branch terkunci', (tester) async {
    await _pump(
      tester,
      size: _phone,
      repository: FakeAttendanceRepository(),
    );

    expect(find.text('Cabang Budi Santoso'), findsOneWidget);
    expect(find.text('Cabang Utama'), findsOneWidget);
    expect(find.text('Cabang utama'), findsOneWidget);
    expect(find.text('Cabang Barat'), findsOneWidget);

    final homeSwitch = tester.widget<Switch>(
      find.descendant(
        of: find.byKey(const ValueKey('employee-branch-store-a')),
        matching: find.byType(Switch),
      ),
    );
    expect(homeSwitch.value, isTrue);
    expect(homeSwitch.onChanged, isNull);
  });

  testWidgets('mengaktifkan cabang kedua memanggil RPC dan refresh', (
    tester,
  ) async {
    final repository = FakeAttendanceRepository();
    var updated = 0;
    await _pump(
      tester,
      size: _phone,
      repository: repository,
      onUpdated: () => updated += 1,
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('employee-branch-store-b')),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.toggleCount, 1);
    expect(repository.branchB, isTrue);
    expect(updated, 1);
    final branchSwitch = tester.widget<Switch>(
      find.descendant(
        of: find.byKey(const ValueKey('employee-branch-store-b')),
        matching: find.byType(Switch),
      ),
    );
    expect(branchSwitch.value, isTrue);
  });

  testWidgets('error server ditampilkan sebagai snackbar', (tester) async {
    final repository = FakeAttendanceRepository()
      ..lastError = const PostgrestException(
        message: 'Akses branch ditolak',
        code: '42501',
      );
    await _pump(tester, size: _phone, repository: repository);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('employee-branch-store-b')),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Anda tidak berhak melakukan tindakan ini.'), findsOneWidget);
    expect(find.textContaining('Akses branch ditolak'), findsNothing);
  });

  for (final size in [_phone, _tablet]) {
    testWidgets(
      'layout cabang aman pada ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        await _pump(
          tester,
          size: size,
          repository: FakeAttendanceRepository(),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Cabang Budi Santoso'), findsOneWidget);
      },
    );
  }
}
