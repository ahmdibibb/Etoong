import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final size in [
    const Size(360, 800),
    const Size(1024, 720),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Kunci sesi perangkat berakhir $size × $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        const branchName = 'Laut istimewa dengan nama cabang yang panjang';
        SharedPreferences.setMockInitialValues({
          'device_branch_label': ['cabang', 'Laut Meriah', branchName],
        });
        const employee = DeviceEmployee(
          employeeId: 'owner',
          name: 'Nina',
          locked: false,
        );
        final container = ProviderContainer.test(
          overrides: [
            deviceTokenProvider.overrideWith((_) async => 'token-uji'),
            deviceRosterProvider.overrideWith(
              (_) async => (storeId: 'cabang', employees: [employee]),
            ),
            currentUserIdProvider.overrideWithValue(employee.employeeId),
            profileProvider.overrideWith((_) async => null),
            isOfflineProvider.overrideWithValue(false),
          ],
        );
        container.read(deviceSessionEndedProvider.notifier).lock();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const LockHost(
                enabled: false,
                child: Scaffold(body: Text('Beranda')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final message = find.text(
          'Sesi Anda berakhir karena akun ini masuk di perangkat cabang lain. '
          'Masukkan PIN untuk melanjutkan.',
        );
        expect(message.hitTestable(), findsOneWidget);
        expect(find.text('Cabang'), findsOneWidget);
        expect(find.text(branchName), findsOneWidget);
        expect(find.text('Laut Meriah'), findsNothing);
        await tester.ensureVisible(message);
        await tester.pumpAndSettle();
        expect(
          tester
              .getRect(find.byType(ListView))
              .contains(tester.getBottomRight(message) - const Offset(1, 1)),
          isTrue,
        );
        expect(find.text('Beranda'), findsNothing);
        for (final target in [
          find.widgetWithText(OutlinedButton, employee.name),
          find.widgetWithText(InkWell, '6'),
        ]) {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48));
          expect(target.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
