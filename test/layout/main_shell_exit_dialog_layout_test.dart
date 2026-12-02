import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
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
          lowStockCount: 2,
        ),
        stores: const [],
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
        'dialog keluar aplikasi bebas overflow ${size.width.toInt()}x${size.height.toInt()} x $scale',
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
          container.read(workspaceProvider.notifier).enterPusat();
          await container.read(appAccessProvider.future);
          final router = container.read(routerProvider);
          router.go('/business');

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: router,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: child!,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Keluar dari aplikasi?'), findsOneWidget);
          expect(
            find.text(
              'Data tetap tersimpan. Pilih Kunci layar bila hanya meninggalkan perangkat sebentar.',
            ),
            findsOneWidget,
          );
          final batal = find.widgetWithText(TextButton, 'Batal');
          final keluar = find.widgetWithText(FilledButton, 'Keluar');
          expect(tester.getSize(batal).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(batal).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(keluar).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(keluar).width, greaterThanOrEqualTo(48));
        },
      );
    }
  }
}
