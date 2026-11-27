import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(autoLockMinutes: 0);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'device_branch_label': ['cabang', 'Kedai Kopi Nusantara', 'Cabang Pasar'],
    }),
  );

  for (final size in const [
    Size(360, 800),
    Size(800, 360),
    Size(800, 1280),
    Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final state in [
        'daftar',
        'sesi email',
        'hitung mundur',
        'offline',
      ]) {
        testWidgets(
          'layar kunci ${size.width}x${size.height}, teks $scale, $state',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = size;
            tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
            tester.view.viewPadding = tester.view.padding;
            addTearDown(tester.view.reset);

            final locked = state == 'hitung mundur';
            final offline = state == 'offline';
            final hasToken = state != 'sesi email';
            const name = 'Nina Sri Rahayu Karyawan Cabang Utama';
            final until = DateTime.now().add(const Duration(minutes: 12));
            final container = ProviderContainer(
              retry: (_, _) => null,
              overrides: [
                isOfflineProvider.overrideWithValue(offline),
                deviceTokenProvider.overrideWith(
                  (_) async => hasToken ? 'token' : null,
                ),
                deviceRosterProvider.overrideWith(
                  (_) async => (
                    storeId: 'cabang',
                    employees: [
                      DeviceEmployee(
                        employeeId: 'nina',
                        name: name,
                        locked: locked,
                        lockedUntil: locked ? until : null,
                        pinIsDefault: true,
                      ),
                      const DeviceEmployee(
                        employeeId: 'sari',
                        name: 'Sari Ayu Setiawati Karyawan Cabang Utama',
                        locked: false,
                      ),
                    ],
                  ),
                ),
                currentUserIdProvider.overrideWithValue('nina'),
                profileProvider.overrideWith(
                  (_) async => Profile(
                    id: 'nina',
                    fullName: name,
                    email: 'nina@example.test',
                    createdAt: DateTime(2026),
                  ),
                ),
                settingsProvider.overrideWith(_Settings.new),
              ],
            );
            addTearDown(container.dispose);
            container.read(lockProvider.notifier).lock();
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: true,
                    ),
                    child: child!,
                  ),
                  home: const LockHost(child: Scaffold(body: Text('Sesi'))),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Sesi'), findsNothing);
            expect(find.byType(AppBar), findsNothing);

            final picker = find.widgetWithText(OutlinedButton, name);
            final pad = find.byType(PinPad);
            Future<void> checkTarget(Finder finder) async {
              expect(finder, findsOneWidget);
              await tester.ensureVisible(finder);
              await tester.pump();
              final rect = tester.getRect(finder);
              expect(rect.width, greaterThanOrEqualTo(48));
              expect(rect.height, greaterThanOrEqualTo(48));
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(size.width));
              expect(rect.top, greaterThanOrEqualTo(24));
              expect(rect.bottom, lessThanOrEqualTo(size.height - 16));
            }

            await checkTarget(picker);
            expect(pad, findsOneWidget);
            expect(tester.widget<PinPad>(pad).enabled, !locked && !offline);
            final keys = find.descendant(
              of: pad,
              matching: find.byType(InkWell),
            );
            expect(keys, findsNWidgets(12));
            for (var i = 0; i < 12; i++) {
              await checkTarget(keys.at(i));
            }

            if (offline) {
              expect(
                find.text('Sambungkan ke internet untuk membuka layar.'),
                findsOneWidget,
              );
            }
            if (locked) {
              expect(
                find.textContaining('Terkunci. Coba lagi dalam'),
                findsOneWidget,
              );
              await checkTarget(find.widgetWithText(TextButton, 'Muat ulang'));
            }
            if (state == 'daftar') {
              expect(find.text('PIN awal: 123456'), findsOneWidget);
            }
            if (!offline) {
              await checkTarget(picker);
              await tester.tap(picker);
              await tester.pumpAndSettle();
              expect(find.byType(TextField), findsOneWidget);
              expect(
                find.byType(MenuItemButton),
                findsNWidgets(hasToken ? 2 : 1),
              );
              await checkTarget(find.byType(TextField));
              await checkTarget(find.byType(MenuItemButton).last);
              await tester.tap(find.byType(MenuItemButton).last);
              await tester.pumpAndSettle();
              expect(find.byType(TextField), findsNothing);
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          },
        );
      }
    }
  }
}
