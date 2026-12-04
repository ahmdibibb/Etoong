import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/cash_shift_report.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/features/registers/screens/register_management_screen.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/all_transactions_screen.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:etoong/screens/reports/widgets/report_date_filter.dart';
import 'package:etoong/screens/reports/widgets/report_dimension_filter.dart';

const _viewports = <Size>[
  Size(360, 800),
  Size(393, 851),
  Size(1024, 720),
  Size(1280, 800),
];

const _scales = <double>[1.0, 1.3, 1.5, 2.0];

class _OwnerAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {
      Perm.reportsView,
      Perm.posSell,
      Perm.storeSettings,
      Perm.shiftManage,
    },
  );
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'st1',
      name: 'Cabang Utama Merdeka Bandung',
      organizationId: 'org',
      organizationName: 'Usaha Uji',
      isActive: true,
      isCurrent: true,
      role: 'owner',
      inventoryEnabled: true,
      canManage: true,
    ),
    Branch(
      id: 'st2',
      name: 'Cabang Selatan Raya',
      organizationId: 'org',
      organizationName: 'Usaha Uji',
      isActive: true,
      isCurrent: false,
      role: 'owner',
      inventoryEnabled: true,
      canManage: true,
    ),
  ];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'st1',
    storeName: 'Cabang Utama Merdeka Bandung',
    isLoaded: true,
  );
}

class _ActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _ShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

class _ShiftRepository extends CashShiftRepository {
  @override
  Future<List<CashShiftReport>> fetchShiftReports({
    required List<String>? storeIds,
    required DateTime start,
    required DateTime end,
    CashShiftReport? before,
    required int limit,
  }) async => const [];
}

class _Workspace extends WorkspaceNotifier {
  _Workspace() : super(OwnerWorkspace.pusat);
}

class _RegisterMgmt extends RegisterManagementNotifier {
  _RegisterMgmt(this.items);
  final List<Register> items;

  @override
  Future<List<Register>> build() async => items;
}

class _SelectedReg extends SelectedRegisterNotifier {
  _SelectedReg(this.selected);
  final Register? selected;

  @override
  Future<Register?> build() async => selected;
}

class _EmptyCart extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

FinancialReport _sampleReport() {
  final day = DateTime(2026, 12, 1);
  return FinancialReport(
    meta: FinancialReportMeta(
      startDate: day,
      endDate: day,
      timezone: 'Asia/Jakarta',
      scope: ReportScope.organization,
      storeIds: const ['st1'],
      storeNames: const ['Cabang Utama Merdeka Bandung'],
      registerId: null,
      shiftId: null,
      paymentMethod: null,
      expensesIncluded: true,
      days: 1,
      generatedAt: day,
    ),
    totals: const FinancialReportTotals(
      netSales: 1500000,
      grossReceipts: 1650000,
      transactionCount: 12,
    ),
  );
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('U2-8 Layout Verifikasi', () {
    for (final size in _viewports) {
      for (final scale in _scales) {
        testWidgets(
          'ReportScreen ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  currentUserProvider.overrideWithValue(null),
                  currentUserIdProvider.overrideWithValue('owner-1'),
                  cashierModeProvider.overrideWithValue(false),
                  workspaceProvider.overrideWith(_Workspace.new),
                  authStateProvider.overrideWith(
                    (_) => const Stream<AuthState>.empty(),
                  ),
                  settingsProvider.overrideWith(_Settings.new),
                  storeAccessProvider.overrideWith(_OwnerAccess.new),
                  activeShiftProvider.overrideWith(_ActiveShift.new),
                  branchesProvider.overrideWith(_Branches.new),
                  authorizedRegistersProvider.overrideWith((_) async => []),
                  shiftHistoryProvider.overrideWith(_ShiftHistory.new),
                  reportDataProvider.overrideWith((_) async => _sampleReport()),
                  reportTransactionsProvider.overrideWith((_) async => []),
                  cashShiftRepositoryProvider.overrideWithValue(
                    _ShiftRepository(),
                  ),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const ReportScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final dateRect = tester.getRect(find.byType(ReportDateFilter));
            final outletRect = tester.getRect(find.byType(ReportOutletFilter));
            if (size.width >= 600) {
              expect(
                outletRect.left,
                greaterThanOrEqualTo(dateRect.right),
                reason: 'Outlet filter harus sebaris dengan filter periode di tablet',
              );
            } else {
              expect(
                outletRect.top,
                greaterThanOrEqualTo(dateRect.bottom),
                reason: 'Outlet filter menumpuk di bawah periode di HP',
              );
            }
          },
        );

        testWidgets(
          'AllTransactionsScreen ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final txs = [
              Transaction(
                id: 'tx-1',
                invoiceNumber: 'INV-001',
                totalAmount: 50000,
                paymentMethod: 'Cash',
                createdAt: DateTime(2026, 12, 1, 10),
              ),
            ];

            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  storeAccessProvider.overrideWith(_OwnerAccess.new),
                  filteredTransactionsProvider.overrideWith((_) async => txs),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const AllTransactionsScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            _expectTarget(tester, find.widgetWithText(ChoiceChip, 'Semua'));
            _expectTarget(tester, find.widgetWithText(FilterChip, 'Dibatalkan'));
          },
        );

        testWidgets(
          'RegisterManagementScreen ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            const regs = [
              Register(
                id: 'r1',
                storeId: 'st1',
                code: 'REG-01',
                name: 'Kasir Utama Pintu Depan',
                isActive: true,
              ),
              Register(
                id: 'r2',
                storeId: 'st1',
                code: 'REG-02',
                name: 'Kasir Belakang Drive Thru',
                isActive: true,
              ),
              Register(
                id: 'r3',
                storeId: 'st1',
                code: 'REG-03',
                name: 'Kasir Teras Cadangan',
                isActive: false,
              ),
            ];

            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  registerManagementProvider.overrideWith(
                    () => _RegisterMgmt(regs),
                  ),
                  selectedRegisterProvider.overrideWith(
                    () => _SelectedReg(regs.first),
                  ),
                  storeAccessProvider.overrideWith(_OwnerAccess.new),
                  cartProvider.overrideWith(_EmptyCart.new),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const RegisterManagementScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final r1 = tester.getTopLeft(
              find.byKey(const ValueKey('register-row-r1')),
            );
            final r2 = tester.getTopLeft(
              find.byKey(const ValueKey('register-row-r2')),
            );
            if (size.width >= 600 && scale < 2.0) {
              expect(r2.dx, greaterThan(r1.dx));
            } else {
              expect(r2.dy, greaterThan(r1.dy));
            }
            _expectTarget(
              tester,
              find.byKey(const ValueKey('register-status-r1')),
            );
          },
        );

        testWidgets(
          'ThisDeviceSettingsScreen ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            const regA = Register(
              id: 'r1',
              storeId: 'st1',
              code: 'KSR-01',
              name: 'Kasir Utama',
              isActive: true,
            );
            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  currentRoleProvider.overrideWithValue(StoreRole.owner),
                  currentUserIdProvider.overrideWithValue('owner-1'),
                  canProvider(Perm.storeSettings).overrideWithValue(true),
                  canProvider(Perm.shiftManage).overrideWithValue(true),
                  settingsProvider.overrideWith(_Settings.new),
                  isOfflineProvider.overrideWithValue(false),
                  deviceTokenProvider.overrideWith((_) async => 'tok-1'),
                  cashRegisterStatusProvider.overrideWithValue(
                    const CashRegisterStatus(CashRegisterMode.closed),
                  ),
                  authorizedRegistersProvider.overrideWith((_) async => [regA]),
                  selectedRegisterProvider.overrideWith(
                    () => _SelectedReg(regA),
                  ),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const ThisDeviceSettingsScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.text('Perangkat ini'), findsOneWidget);
            _expectTarget(
              tester,
              find.byKey(const ValueKey('anchored-select-trigger')),
            );
          },
        );
      }
    }
  });
}
