import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:etoong/widgets/owner_outlet_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

class _OverviewRepo extends BusinessOverviewRepository {
  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async =>
      BusinessOverview(
        generatedAt: DateTime.utc(2026, 12, 3, 8, 0),
        days: days,
        totals: const BusinessOverviewTotals(
          netSalesToday: 1200000,
          transactionCountToday: 15,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 5400000,
          openShiftCount: 1,
          staleOpenShiftCount: 0,
          lowStockCount: 0,
        ),
        stores: const [],
      );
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
  }) async => const [];
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

class _EmptyPurchases extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => const [];
}

class _EmptyOpnames extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => const [];
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  required String role,
  required OwnerWorkspace workspace,
  required String initialPath,
  String? deviceToken,
  String userName = employeeName,
  String branchName = outletName,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final branches = [
    Branch(
      id: 'outlet',
      organizationId: 'org-1',
      organizationName: 'Usaha Uji',
      name: branchName,
      address: 'Jl. Merdeka 1',
      phone: '0812',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: role,
      isCurrent: true,
      canManage: role == StoreRole.owner || role == StoreRole.manager,
    ),
  ];

  final container = ProviderContainer.test(
    overrides: [
      ...mainNavigationOverrides(
        role: role,
        branches: branches,
        userName: userName,
        settingsName: branchName,
        loadToken: (_) => deviceToken,
      ),
      currentUserIdProvider.overrideWithValue('user-uji'),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
      activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
      teamListProvider.overrideWith(_TeamNotifier.new),
      purchaseInvoicesProvider.overrideWith(_EmptyPurchases.new),
      stockOpnameSessionsProvider.overrideWith(_EmptyOpnames.new),
      stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
    ],
  );
  addTearDown(container.dispose);

  if (role == StoreRole.owner) {
    if (workspace == OwnerWorkspace.outlet) {
      container.read(workspaceProvider.notifier).enterOutlet();
    } else {
      container.read(workspaceProvider.notifier).enterPusat();
    }
  }

  final router = container.read(routerProvider);
  addTearDown(router.dispose);
  router.go(initialPath);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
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

  final roleCases = [
    (
      label: 'Pemilik pusat',
      role: StoreRole.owner,
      workspace: OwnerWorkspace.pusat,
      path: '/business',
      token: null as String?,
      expectedRole: 'Pemilik',
      expectedOutlet: 'Seluruh usaha',
    ),
    (
      label: 'Pemilik outlet',
      role: StoreRole.owner,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: null as String?,
      expectedRole: 'Pemilik',
      expectedOutlet: 'Outlet $outletName',
    ),
    (
      label: 'Manajer',
      role: StoreRole.manager,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: 'tok-1' as String?,
      expectedRole: 'Manajer',
      expectedOutlet: 'Outlet $outletName',
    ),
    (
      label: 'Kasir',
      role: StoreRole.cashier,
      workspace: OwnerWorkspace.outlet,
      path: '/pos',
      token: 'tok-1' as String?,
      expectedRole: 'Kasir',
      expectedOutlet: 'Outlet $outletName',
    ),
    (
      label: 'Gudang',
      role: StoreRole.warehouse,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: 'tok-1' as String?,
      expectedRole: 'Gudang',
      expectedOutlet: 'Outlet $outletName',
    ),
    (
      label: 'Staf lama',
      role: StoreRole.staff,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: 'tok-1' as String?,
      expectedRole: 'Staf (tidak dipakai lagi)',
      expectedOutlet: 'Outlet $outletName',
    ),
  ];

  for (final item in roleCases) {
    testWidgets(
      'tablet tanpa BranchEmployeeHeader & identitas menu samping sempit/lebar (${item.label})',
      (tester) async {
        await _pumpApp(
          tester,
          size: const Size(1280, 800),
          role: item.role,
          workspace: item.workspace,
          initialPath: item.path,
          deviceToken: item.token,
        );

        expect(find.byType(BranchEmployeeHeader), findsNothing);
        if (item.workspace == OwnerWorkspace.outlet &&
            item.role == StoreRole.owner) {
          expect(find.byType(OwnerOutletBanner), findsOneWidget);
        }

        final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
        final identity = find.byKey(const ValueKey('tablet-side-menu-identity'));
        expect(sideMenu, findsOneWidget);
        expect(identity, findsOneWidget);

        // Kunci layar di tablet hanya ada di footer menu samping.
        expect(find.byTooltip('Kunci layar'), findsOneWidget);
        expect(
          find.descendant(of: sideMenu, matching: find.byTooltip('Kunci layar')),
          findsOneWidget,
        );

        // Sempit: avatar inisial + tooltip "[nama] · [peran] · [outlet]", teks detail tersembunyi.
        final expectedTooltip =
            '$employeeName · ${item.expectedRole} · ${item.expectedOutlet}';
        expect(
          find.descendant(
            of: identity,
            matching: find.byTooltip(expectedTooltip),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: identity, matching: find.text(employeeName)),
          findsNothing,
        );
        expect(
          find.descendant(of: identity, matching: find.text(item.expectedOutlet)),
          findsNothing,
        );

        // Lebarkan menu samping -> blok identitas menampilkan nama, peran, dan outlet.
        await tester.tap(find.byTooltip('Buka menu').first);
        await tester.pumpAndSettle();

        expect(
          find.descendant(of: identity, matching: find.text(employeeName)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: identity, matching: find.text(item.expectedRole)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: identity, matching: find.text(item.expectedOutlet)),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('HP Pemilik pusat mempertahankan header satu baris "[nama] · Pemilik"', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      size: const Size(360, 800),
      role: StoreRole.owner,
      workspace: OwnerWorkspace.pusat,
      initialPath: '/business',
    );

    final header = find.byType(BranchEmployeeHeader);
    expect(header, findsOneWidget);
    expect(
      find.descendant(
        of: header,
        matching: find.text('$employeeName · Pemilik'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: header,
        matching: find.textContaining('Ringkasan Usaha'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: header, matching: find.byTooltip('Kunci layar')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in const [
    Size(360, 800),
    Size(1024, 720),
    Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'layout identitas nama & outlet panjang ${size.width.toInt()}x${size.height.toInt()} × $scale',
        (tester) async {
          const longName = 'Siti Nurhaliza Putri Wijaya Kusuma Negara';
          const longBranch = 'Cabang Utama Kebayoran Baru Jakarta Selatan';
          await _pumpApp(
            tester,
            size: size,
            textScale: scale,
            role: StoreRole.owner,
            workspace: OwnerWorkspace.outlet,
            initialPath: '/dashboard',
            userName: longName,
            branchName: longBranch,
          );
          expect(tester.takeException(), isNull);

          if (size.shortestSide >= 600) {
            expect(find.byType(BranchEmployeeHeader), findsNothing);
            await tester.tap(find.byTooltip('Buka menu').first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final identity = find.byKey(
              const ValueKey('tablet-side-menu-identity'),
            );
            expect(
              find.descendant(of: identity, matching: find.text(longName)),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: identity,
                matching: find.text('Outlet $longBranch'),
              ),
              findsOneWidget,
            );
          } else {
            expect(find.byType(BranchEmployeeHeader), findsOneWidget);
            expect(
              tester.getSize(find.byType(BranchEmployeeHeader)).height,
              lessThanOrEqualTo(76),
            );
          }
        },
      );
    }
  }
}
