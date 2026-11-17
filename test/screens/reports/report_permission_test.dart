import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

class _FakeSettings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeName: 'Cabang Utama',
    isLoaded: true,
  );
}

class _EmptyActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _EmptyBranches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [];
}

class _EmptyShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

FinancialReport _report() => FinancialReport(
  meta: FinancialReportMeta(
    startDate: DateTime(2026, 11, 4),
    endDate: DateTime(2026, 11, 4),
    timezone: 'Asia/Jakarta',
    scope: ReportScope.store,
    storeIds: const ['st1'],
    storeNames: const ['Cabang Utama'],
    registerId: null,
    shiftId: null,
    paymentMethod: null,
    expensesIncluded: true,
    days: 1,
    generatedAt: DateTime(2026, 11, 4),
  ),
  totals: const FinancialReportTotals(netSales: 150000, transactionCount: 2),
);

Future<void> _pump(
  WidgetTester tester, {
  required String role,
  required Set<String> permissions,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        authStateProvider.overrideWith(
          (ref) => const Stream<AuthState>.empty(),
        ),
        storeAccessProvider.overrideWith(
          () => _AccessNotifier(role, permissions),
        ),
        settingsProvider.overrideWith(_FakeSettings.new),
        activeShiftProvider.overrideWith(_EmptyActiveShift.new),
        branchesProvider.overrideWith(_EmptyBranches.new),
        authorizedRegistersProvider.overrideWith((ref) async => const []),
        shiftHistoryProvider.overrideWith(_EmptyShiftHistory.new),
        reportDataProvider.overrideWith((ref) async => _report()),
        reportTransactionsProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        home: const ReportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  group('Laporan: akses mengikuti reports.view', () {
    testWidgets('pemegang reports.view melihat angka dan aksi ekspor', (
      tester,
    ) async {
      await _pump(
        tester,
        role: StoreRole.manager,
        permissions: {Perm.reportsView},
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.byTooltip('Ekspor PDF'), findsOneWidget);
      expect(find.byTooltip('Ekspor Excel'), findsOneWidget);
      expect(find.text('Unduh PDF'), findsOneWidget);
      expect(find.text('Unduh Excel'), findsOneWidget);
    });

    testWidgets(
      'tanpa reports.view layar menolak dan tidak menawarkan ekspor',
      (tester) async {
        await _pump(
          tester,
          role: StoreRole.cashier,
          permissions: {Perm.posSell, Perm.expensesRecord},
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Laporan'), findsNothing);
        expect(find.text('Unduh PDF'), findsNothing);
        expect(find.byTooltip('Ekspor PDF'), findsNothing);
        expect(
          find.textContaining('tidak memiliki izin melihat laporan'),
          findsOneWidget,
        );
        expect(find.textContaining('reports.view'), findsOneWidget);
      },
    );
  });
}
