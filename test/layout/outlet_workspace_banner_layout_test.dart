import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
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
        stores: const [
          BusinessOverviewStore(
            storeId: 'outlet',
            name: outletName,
            netSalesToday: 1200000,
            transactionCountToday: 15,
            voidedCountToday: 0,
            voidedAmountToday: 0,
            netSalesRange: 5400000,
            daily: [],
            openShiftCount: 1,
            staleOpenShiftCount: 0,
            lowStockCount: 0,
          ),
        ],
      );
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final size in [
    const Size(360, 800),
    const Size(1024, 720),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'pita outlet dan dialog Masuk outlet bebas overflow ${size.width.toInt()}x${size.height.toInt()} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final container = ProviderContainer.test(
            overrides: [
              ...mainNavigationOverrides(role: StoreRole.owner),
              currentUserIdProvider.overrideWithValue('user-uji'),
              appAccessProvider.overrideWith((_) => AppAccessState.ready),
              businessOverviewRepositoryProvider.overrideWithValue(
                _OverviewRepo(),
              ),
            ],
          );
          addTearDown(container.dispose);
          container.read(workspaceProvider.notifier).enterOutlet();
          await container.read(appAccessProvider.future);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: child!,
                ),
                home: const Scaffold(
                  body: Column(
                    children: [
                      OwnerOutletBanner(),
                      Expanded(child: BusinessOverviewScreen()),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const ValueKey('owner-outlet-banner')),
            findsOneWidget,
          );
          final backBtn = find.widgetWithText(
            FilledButton,
            'Kembali ke Ringkasan Usaha',
          );
          expect(tester.getSize(backBtn).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(backBtn).width, greaterThanOrEqualTo(48));

          final enterBtn = find.widgetWithText(FilledButton, 'Masuk outlet').first;
          await tester.scrollUntilVisible(
            enterBtn,
            150,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.pumpAndSettle();
          await tester.tap(enterBtn);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Masuk ke outlet $outletName?'), findsOneWidget);
          final cancelBtn = find.widgetWithText(TextButton, 'Batal');
          final confirmBtn = find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(FilledButton, 'Masuk outlet'),
          );
          expect(tester.getSize(cancelBtn).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(confirmBtn).height, greaterThanOrEqualTo(48));
        },
      );
    }
  }
}
