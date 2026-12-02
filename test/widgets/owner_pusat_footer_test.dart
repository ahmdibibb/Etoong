import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/pos/widgets/open_cash_register_popup.dart';
import 'package:etoong/widgets/app_drawer.dart';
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
        generatedAt: DateTime.utc(2026, 12, 2, 8, 0),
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

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required Size size,
  required CashRegisterStatus registerStatus,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  String initialPath = '/business',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer.test(
    overrides: [
      ...mainNavigationOverrides(role: StoreRole.owner, fakeRegister: false),
      currentUserIdProvider.overrideWithValue('user-uji'),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
      cashRegisterStatusProvider.overrideWithValue(registerStatus),
    ],
  );
  addTearDown(container.dispose);

  if (workspace == OwnerWorkspace.outlet) {
    container.read(workspaceProvider.notifier).enterOutlet();
  } else {
    container.read(workspaceProvider.notifier).enterPusat();
  }
  await container.read(appAccessProvider.future);
  final router = container.read(routerProvider);
  router.go(initialPath);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('F1-4 Menu pusat tanpa aksi kasir (U15)', () {
    testWidgets(
      'HP: Pemilik pusat hanya melihat Kunci layar di footer drawer; setelah Masuk outlet melihat Buka Kasir',
      (tester) async {
        final container = await _pump(
          tester,
          size: const Size(360, 800),
          registerStatus: const CashRegisterStatus(CashRegisterMode.closed),
          workspace: OwnerWorkspace.pusat,
          initialPath: '/business',
        );

        await tester.tap(find.byTooltip('Buka menu'));
        await tester.pumpAndSettle();

        final drawer = find.byType(AppDrawer);
        final drawerScroll = find
            .descendant(of: drawer, matching: find.byType(Scrollable))
            .first;
        await tester.scrollUntilVisible(
          find.descendant(of: drawer, matching: find.text('Kunci layar')),
          200,
          scrollable: drawerScroll,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Kunci layar')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Buka Kasir')),
          findsNothing,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Tutup Kasir')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: drawer,
            matching: find.byType(CashRegisterNotice),
          ),
          findsNothing,
        );

        // Tutup drawer, masuk ke ruang kerja outlet, dan cek kembali.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        container.read(workspaceProvider.notifier).enterOutlet();
        container.read(routerProvider).go('/dashboard');
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Buka menu'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.descendant(of: drawer, matching: find.text('Buka Kasir')),
          200,
          scrollable: find
              .descendant(of: drawer, matching: find.byType(Scrollable))
              .first,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Buka Kasir')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'HP: Pemilik pusat menyembunyikan notice laci stale/error di footer drawer',
      (tester) async {
        final staleShift = CashShift(
          id: 's1',
          storeId: 'outlet',
          registerId: 'r1',
          shiftNumber: 'SH-01',
          openedBy: 'user-uji',
          openingCash: 100000,
          isStale: true,
          openedAt: DateTime.now().subtract(const Duration(days: 2)),
          status: 'open',
        );
        await _pump(
          tester,
          size: const Size(360, 800),
          registerStatus: CashRegisterStatus(
            CashRegisterMode.open,
            shift: staleShift,
          ),
          workspace: OwnerWorkspace.pusat,
          initialPath: '/business',
        );

        await tester.tap(find.byTooltip('Buka menu'));
        await tester.pumpAndSettle();

        final drawer = find.byType(AppDrawer);
        expect(
          find.descendant(
            of: drawer,
            matching: find.byType(CashRegisterNotice),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: drawer, matching: find.text('Tutup Kasir')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Tablet: Pemilik pusat hanya melihat Kunci layar di footer menu samping; setelah Masuk outlet melihat Buka Kasir',
      (tester) async {
        final container = await _pump(
          tester,
          size: const Size(1280, 800),
          registerStatus: const CashRegisterStatus(CashRegisterMode.closed),
          workspace: OwnerWorkspace.pusat,
          initialPath: '/business',
        );

        final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
        expect(
          find.descendant(of: sideMenu, matching: find.byTooltip('Kunci layar')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sideMenu, matching: find.byTooltip('Buka Kasir')),
          findsNothing,
        );

        await tester.tap(find.byTooltip('Buka menu'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: sideMenu, matching: find.text('Kunci layar')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sideMenu, matching: find.text('Buka Kasir')),
          findsNothing,
        );

        // Masuk ke ruang kerja outlet: Buka Kasir kembali tampil.
        container.read(workspaceProvider.notifier).enterOutlet();
        container.read(routerProvider).go('/dashboard');
        await tester.pumpAndSettle();

        expect(
          find.descendant(of: sideMenu, matching: find.text('Buka Kasir')),
          findsOneWidget,
        );
      },
    );
  });
}
