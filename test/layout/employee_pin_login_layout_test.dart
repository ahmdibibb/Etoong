import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _employee = DeviceEmployee(
  employeeId: 'aktif',
  name: 'Nama Karyawan dengan Beberapa Kata',
  locked: false,
  pinIsDefault: true,
);
const _locked = DeviceEmployee(
  employeeId: 'terkunci',
  name: 'Karyawan Terkunci',
  locked: true,
);

void main() {
  for (final size in const [Size(360, 800), Size(1024, 720), Size(1280, 800)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Masuk PIN $size skala $scale', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        await DeviceStorage().saveBranchLabel(
          'cabang',
          'Laut Meriah',
          'Laut istimewa dengan nama cabang yang panjang',
        );

        Future<void> pump(
          List<DeviceEmployee> employees, {
          bool offline = false,
        }) async {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                deviceRosterProvider.overrideWith(
                  (_) async => (storeId: 'cabang', employees: employees),
                ),
                isOfflineProvider.overrideWithValue(offline),
              ],
              child: MaterialApp(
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
          expect(tester.takeException(), isNull);
        }

        Future<void> target(Finder button, {bool tap = false}) async {
          expect(button, findsOneWidget);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          final dimensions = tester.getSize(button);
          expect(dimensions.width, greaterThanOrEqualTo(48));
          expect(dimensions.height, greaterThanOrEqualTo(48));
          if (tap) {
            await tester.tap(button);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        }

        final picker = find.widgetWithText(OutlinedButton, 'Pilih Karyawan');
        final pin = find.byType(PinPad);
        await pump([_employee, _locked]);
        expect(find.text('Laut Meriah'), findsNothing);
        expect(find.text('Cabang'), findsOneWidget);
        final branch = tester.getRect(
          find.text('Laut istimewa dengan nama cabang yang panjang'),
        );
        final selection = tester.getRect(picker);
        if (size.shortestSide >= 600) {
          expect(branch.right, lessThan(selection.left));
        } else {
          expect(branch.bottom, lessThan(selection.top));
        }

        await target(picker, tap: true);
        await target(
          find.widgetWithText(MenuItemButton, _employee.name),
          tap: true,
        );
        expect(find.text('PIN awal: 123456'), findsOneWidget);
        await target(find.widgetWithText(InkWell, '6'));
        await target(
          find.widgetWithText(OutlinedButton, _employee.name),
          tap: true,
        );
        final locked = find.widgetWithText(MenuItemButton, _locked.name);
        await target(locked);
        expect(tester.widget<MenuItemButton>(locked).onPressed, isNull);
        expect(find.text('Terkunci'), findsOneWidget);

        await DeviceStorage().saveLastEmployee(_locked.employeeId);
        await pump([
          _employee,
          DeviceEmployee.fromJson({
            'employee_id': _locked.employeeId,
            'name': _locked.name,
            'locked': true,
            'locked_until': DateTime.now()
                .add(const Duration(minutes: 2))
                .toUtc()
                .toIso8601String(),
          }),
        ]);
        final countdown = find.textContaining(
          RegExp(r'^Terkunci\. Coba lagi dalam \d{2}:\d{2}\.$'),
        );
        await tester.ensureVisible(countdown);
        await tester.pumpAndSettle();
        final viewport = tester.getRect(find.byType(ListView));
        final message = tester.getRect(countdown);
        expect(message.top, greaterThanOrEqualTo(viewport.top));
        expect(message.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(tester.widget<PinPad>(pin).enabled, isFalse);
        await target(
          find.widgetWithText(OutlinedButton, _locked.name),
          tap: true,
        );
        await target(locked);
        expect(tester.widget<MenuItemButton>(locked).onPressed, isNull);
        expect(countdown, findsWidgets);
        await DeviceStorage().saveLastEmployee(null);

        await pump([
          _employee,
          for (var i = 0; i < 20; i++)
            DeviceEmployee(
              employeeId: '$i',
              name: 'Karyawan $i',
              locked: false,
            ),
        ]);
        await target(picker, tap: true);
        final search = find.byType(TextField);
        await target(search);
        await tester.enterText(search, 'Karyawan 19');
        await tester.pumpAndSettle();
        await target(
          find.widgetWithText(MenuItemButton, 'Karyawan 19'),
          tap: true,
        );

        await pump([]);
        expect(find.text('Belum ada karyawan di cabang ini.'), findsOneWidget);
        await target(find.widgetWithText(TextButton, 'Muat ulang'), tap: true);

        await pump([_employee], offline: true);
        await target(picker, tap: true);
        await target(
          find.widgetWithText(MenuItemButton, _employee.name),
          tap: true,
        );
        expect(
          find.text('Sambungkan perangkat ke internet untuk masuk.'),
          findsOneWidget,
        );
        expect(tester.widget<PinPad>(pin).enabled, isFalse);
        expect(find.text('Masuk dengan email'), findsNothing);
      });
    }
  }
}
