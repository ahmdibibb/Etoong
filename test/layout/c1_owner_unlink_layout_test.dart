import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _viewports = [
  Size(360, 800),
  Size(1024, 720),
  Size(1280, 800),
];

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in _viewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'C1 Lepas perangkat Pemilik (dialog + 2 lokasi) tanpa overflow ${size.width}x${size.height} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          // 1. /device-login dengan daftar karyawan aktif + buka dialog kredensial Pemilik.
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isOfflineProvider.overrideWithValue(false),
                deviceTokenProvider.overrideWith((_) async => 'tok-outlet'),
                deviceRosterProvider.overrideWith(
                  (_) async => (
                    storeId: 'store-1',
                    employees: const [
                      DeviceEmployee(
                        employeeId: 'kasir-1',
                        name: 'Sari Dewi',
                        locked: false,
                      ),
                    ],
                  ),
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
                home: const DeviceLoginScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'device-login');

          final unlinkBtn = find.widgetWithText(
            TextButton,
            'Lepaskan perangkat ini (Pemilik)',
          );
          await tester.ensureVisible(unlinkBtn);
          await tester.pumpAndSettle();
          _expectTarget(tester, unlinkBtn);

          await tester.tap(unlinkBtn);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'dialog open');
          expect(find.text('Email Pemilik'), findsOneWidget);
          expect(find.text('Kata sandi'), findsOneWidget);
          _expectTarget(tester, find.widgetWithText(TextButton, 'Batal'));
          _expectTarget(
            tester,
            find.widgetWithText(FilledButton, 'Lepas perangkat'),
          );

          await tester.tap(find.widgetWithText(TextButton, 'Batal'));
          await tester.pumpAndSettle();

          // 2. Layar kunci dengan deviceSessionEndedProvider true & Pemilik di luar roster.
          await tester.pumpWidget(const SizedBox.shrink());
          final lockContainer = ProviderContainer.test(
            overrides: [
              isOfflineProvider.overrideWithValue(false),
              deviceTokenProvider.overrideWith((_) async => 'tok-outlet'),
              currentUserIdProvider.overrideWithValue('owner-1'),
              profileProvider.overrideWith((_) async => null),
              deviceRosterProvider.overrideWith(
                (_) async => (
                  storeId: 'store-1',
                  employees: const [
                    DeviceEmployee(
                      employeeId: 'kasir-1',
                      name: 'Sari Dewi',
                      locked: false,
                    ),
                  ],
                ),
              ),
            ],
          );
          lockContainer.read(deviceSessionEndedProvider.notifier).lock();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: lockContainer,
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
                  child: Scaffold(body: Text('Tersembunyi')),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'lock screen');

          await tester.scrollUntilVisible(unlinkBtn, 160);
          await tester.pumpAndSettle();
          _expectTarget(tester, unlinkBtn);
        },
      );
    }
  }
}
