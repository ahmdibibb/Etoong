import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/models/business_period.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/main_navigation_fixtures.dart';

class _OverviewRepo extends BusinessOverviewRepository {
  _OverviewRepo(this.outlets);

  final int outlets;

  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async {
    final today = DateTime(2026, 12, 3);
    return BusinessOverview(
      generatedAt: DateTime.utc(2026, 12, 3, 9, 0),
      days: days,
      totals: const BusinessOverviewTotals(
        netSalesToday: 3450000,
        transactionCountToday: 42,
        voidedCountToday: 1,
        voidedAmountToday: 25000,
        netSalesRange: 18500000,
        openShiftCount: 2,
        staleOpenShiftCount: 1,
        lowStockCount: 5,
      ),
      stores: [
        for (var i = 0; i < outlets; i++)
          BusinessOverviewStore(
            storeId: 'outlet-$i',
            name: '$outletName $i',
            netSalesToday: 1725000,
            transactionCountToday: 21,
            voidedCountToday: 0,
            voidedAmountToday: 0,
            netSalesRange: 9250000,
            daily: [
              for (var d = 6; d >= 0; d--)
                BusinessOverviewDay(
                  date: today.subtract(Duration(days: d)),
                  netSales: (7 - d) * 100000,
                ),
            ],
            openShiftCount: 1,
            staleOpenShiftCount: 0,
            lowStockCount: 1,
          ),
      ],
    );
  }
}

class _ActivityRepo extends ActivityLogRepository {
  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async => [
    ActivityLogEntry(
      id: 'act-1',
      storeId: 'outlet-0',
      storeName: '$outletName 0',
      actorId: 'emp-1',
      actorName: employeeName,
      action: 'shift.opened',
      createdAt: DateTime.utc(2026, 12, 3, 8, 30),
    ),
  ];
}

class _Team extends TeamListNotifier {
  _Team(this.members);
  final List<TeamMember> members;

  @override
  Future<List<TeamMember>> build() async => members;
}

class _Devices implements DeviceService {
  _Devices(this.list);
  final List<RegisteredDevice> list;

  @override
  Future<List<RegisteredDevice>> listDevices() async => list;

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  double scale = 1.0,
  String userId = 'owner-1',
  int outlets = 4,
  List<TeamMember> team = const [],
  List<RegisteredDevice> devices = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...mainNavigationOverrides(role: StoreRole.owner),
        currentUserIdProvider.overrideWithValue(userId),
        businessOverviewRepositoryProvider.overrideWithValue(
          _OverviewRepo(outlets),
        ),
        businessFinancialReportProvider.overrideWith(
          (_, _) async => FinancialReport.fromJson({
            'totals': {'net_sales': 3450000, 'transaction_count': 42},
            'daily': [
              {'date': '2026-12-03', 'net_sales': 500000},
              {'date': '2026-12-02', 'net_sales': 350000},
            ],
          }),
        ),
        activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
        teamListProvider.overrideWith(() => _Team(team)),
        deviceServiceProvider.overrideWithValue(_Devices(devices)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const BusinessOverviewScreen(),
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

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'U2-1 tablet 1280x800: 4 KPI sejajar, 2 kolom (Tren 2/3 & Log 1/3), dropdown periode AnchoredSelect',
    (tester) async {
      await _pump(tester, size: const Size(1280, 800), outlets: 3);

      // Keempat kartu KPI sejajar dalam satu baris (dy sama).
      final salesTop = tester.getTopLeft(find.text('Penjualan bersih').first).dy;
      final txTop = tester.getTopLeft(find.text('Transaksi').first).dy;
      final shiftTop = tester.getTopLeft(find.text('Laci terbuka').first).dy;
      final stockTop = tester.getTopLeft(find.text('Stok menipis').first).dy;
      expect((salesTop - txTop).abs(), lessThan(2));
      expect((salesTop - shiftTop).abs(), lessThan(2));
      expect((salesTop - stockTop).abs(), lessThan(2));

      // Pemilih periode KPI memakai AnchoredSelect.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('business-kpi-period')),
          matching: find.byType(AnchoredSelect<BusinessPeriod>),
        ),
        findsOneWidget,
      );

      // Tren (kiri, ~2/3) dan Aktivitas terbaru (kanan, ~1/3) sejajar di bawah outlet.
      final trendRect = tester.getRect(find.text('Tren Penjualan Bersih'));
      final activityRect = tester.getRect(find.text('Log aktivitas terbaru'));
      expect((trendRect.top - activityRect.top).abs(), lessThan(24));
      expect(activityRect.left, greaterThan(trendRect.right));
      final trendCard = tester.getRect(
        find
            .ancestor(
              of: find.text('Tren Penjualan Bersih'),
              matching: find.byType(Container),
            )
            .first,
      );
      final activityCard = tester.getRect(
        find
            .ancestor(
              of: find.text('Log aktivitas terbaru'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((trendCard.top - activityCard.top).abs(), lessThan(2));
      expect(trendCard.width, greaterThan(activityCard.width * 1.8));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'U2-1 checklist menutup per akun di SharedPreferences & otomatis hilang saat langkah selesai',
    (tester) async {
      await _pump(tester, userId: 'owner-a');
      expect(find.text('Langkah awal perangkat & tim'), findsOneWidget);

      final closeBtn = find.byTooltip('Tutup panduan');
      expect(tester.getSize(closeBtn).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(closeBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(closeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Langkah awal perangkat & tim'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(BusinessOnboardingDismissedNotifier.storageKey('owner-a')),
        isTrue,
      );

      // Akun berbeda tetap melihat panduan sebelum ditutup untuk akun tersebut.
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(tester, userId: 'owner-b');
      expect(find.text('Langkah awal perangkat & tim'), findsOneWidget);

      // Otomatis hilang saat karyawan siap & perangkat terdaftar.
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        userId: 'owner-c',
        team: const [
          TeamMember(
            employeeId: 'e1',
            userId: 'u1',
            name: 'Sari',
            role: 'cashier',
            branchNames: ['Cabang 1'],
            branchIds: ['outlet-0'],
            isActive: true,
            status: 'active',
            isInternal: true,
            hasAccount: true,
          ),
        ],
        devices: const [RegisteredDevice(id: 'd1', name: 'Tablet Kasir')],
      );
      expect(find.text('Langkah awal perangkat & tim'), findsNothing);
    },
  );

  for (final size in const [
    Size(360, 800),
    Size(1024, 720),
    Size(1280, 800),
  ]) {
    for (final scale in const [1.0, 1.5, 2.0]) {
      testWidgets(
        'U2-1 Ringkasan Usaha ${size.width.toInt()}x${size.height.toInt()} x $scale',
        (tester) async {
          await _pump(tester, size: size, scale: scale, outlets: 4);
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byTooltip('Tutup panduan')).height, greaterThanOrEqualTo(48));
        },
      );
    }
  }
}
