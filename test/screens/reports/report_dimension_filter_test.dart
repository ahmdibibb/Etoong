import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/screens/reports/widgets/report_dimension_filter.dart';

class _FakeBranches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'st1',
      organizationId: 'org1',
      organizationName: 'Etoong',
      name: 'Cabang Utama',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
    Branch(
      id: 'st2',
      organizationId: 'org1',
      organizationName: 'Etoong',
      name: 'Cabang Dua',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: false,
      canManage: true,
    ),
  ];
}

class _FakeShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => [
    CashShift(
      id: 'sh1',
      storeId: 'st1',
      shiftNumber: 'Shift 1',
      status: 'closed',
      openingCash: 100000,
      openedAt: DateTime(2026, 11, 1, 8),
    ),
  ];
}

Future<void> _pump(
  WidgetTester tester, {
  double fontScale = 1.0,
  double width = 390,
  bool central = false,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('owner'),
        currentRoleProvider.overrideWithValue('owner'),
        cashierModeProvider.overrideWithValue(false),
        workspaceProvider.overrideWith(
          () => WorkspaceNotifier(
            central ? OwnerWorkspace.pusat : OwnerWorkspace.outlet,
          ),
        ),
        branchesProvider.overrideWith(_FakeBranches.new),
        shiftHistoryProvider.overrideWith(_FakeShiftHistory.new),
        authorizedRegistersProvider.overrideWith(
          (ref) async => const [
            Register(
              id: 'rg1',
              storeId: 'st1',
              code: 'KSR1',
              name: 'Kasir Depan',
              isActive: true,
              activeShiftId: 'sh1',
            ),
          ],
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              textScaler: TextScaler.linear(fontScale),
            ),
            child: const SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [ReportOutletFilter(), ReportDimensionFilter()],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('tombol filter membuka lembar filter tanpa overflow', (
    tester,
  ) async {
    await _pump(tester);
    expect(tester.takeException(), isNull);

    expect(find.text('Filter laporan'), findsOneWidget);
    await tester.tap(find.text('Filter laporan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Outlet'), findsNWidgets(2));
    expect(find.text('Cabang Utama'), findsNWidgets(2));
    expect(find.text('Semua outlet'), findsNothing);
    expect(find.text('Metode bayar'), findsOneWidget);
    expect(find.text('Terapkan filter'), findsOneWidget);
  });

  testWidgets('Outlet di lembar filter tersinkron dengan Outlet di atas', (
    tester,
  ) async {
    await _pump(tester, central: true);
    await tester.tap(find.text('Filter laporan'));
    await tester.pumpAndSettle();

    // Register dan shift milik satu cabang: alasannya dinyatakan, bukan
    // sekadar dinonaktifkan tanpa penjelasan.
    expect(
      find.text('Register hanya berlaku untuk satu cabang.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Semua outlet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabang Dua').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Sesi kasir hanya berlaku untuk satu cabang.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Terapkan filter'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReportDimensionFilter)),
    );
    expect(container.read(reportFilterProvider).storeId, 'st2');
    expect(find.text('Cabang Dua'), findsOneWidget);
    expect(
      container.read(reportFilterProvider).scope,
      ReportScope.organization,
    );
  });

  testWidgets('chip filter aktif muncul setelah menerapkan filter', (
    tester,
  ) async {
    await _pump(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReportDimensionFilter)),
    );
    container
        .read(reportFilterProvider.notifier)
        .update(
          ReportFilterState(
            startDate: DateTime(2026, 11, 1),
            endDate: DateTime(2026, 11, 1),
            storeId: 'st1',
            paymentMethod: 'Cash',
          ),
        );
    await tester.pumpAndSettle();

    expect(find.text('Filter laporan (2)'), findsOneWidget);
    expect(find.text('Outlet: Cabang Utama'), findsOneWidget);
    expect(find.text('Metode: Tunai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset mengembalikan filter dimensi ke default', (tester) async {
    await _pump(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReportDimensionFilter)),
    );
    container
        .read(reportFilterProvider.notifier)
        .update(
          ReportFilterState(
            startDate: DateTime(2026, 11, 1),
            endDate: DateTime(2026, 11, 1),
            storeId: 'st1',
            registerId: 'rg1',
            paymentMethod: 'Cash',
          ),
        );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    final filter = container.read(reportFilterProvider);
    expect(filter.storeId, isNull);
    expect(filter.registerId, isNull);
    expect(filter.paymentMethod, isNull);
    // Periode tidak boleh ikut ter-reset.
    expect(filter.startDate, DateTime(2026, 11, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('lembar filter tidak overflow pada text scale 2.0', (
    tester,
  ) async {
    await _pump(tester, fontScale: 2.0, width: 360);
    await tester.tap(find.text('Filter laporan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Terapkan filter'), findsOneWidget);
  });
}
