import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/open_shift_gate_provider.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/screens/pos/widgets/open_shift_gate.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../widgets/branch_navigation_test.dart' show navigationOverrides;

class _DeviceService implements DeviceService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _shift = CashShift(
  id: 'shift',
  storeId: 'store-a',
  registerId: 'register-a',
  shiftNumber: '1',
  status: 'open',
  openingCash: 0,
  expectedCash: 0,
  cashSales: 0,
  nonCashSales: 0,
  priorShiftVoidCash: 0,
  cashInTotal: 0,
  cashOutTotal: 0,
  transactionCount: 0,
  openedAt: DateTime.utc(2026, 11, 25),
  openedBy: 'kasir',
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final size in [
    const Size(360, 800),
    const Size(800, 360),
    const Size(800, 1280),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('H3 ${size.width}x${size.height} skala $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);

        Future<ProviderContainer> show(
          Widget child,
          OpenShiftGateState gate, {
          bool offline = false,
          bool lock = false,
          bool empty = false,
        }) async {
          final container = ProviderContainer(
            overrides: [
              ...navigationOverrides(),
              isOfflineProvider.overrideWithValue(offline),
              openShiftGateProvider.overrideWithValue(gate),
              deviceTokenProvider.overrideWith((_) async => 'token-uji'),
              deviceServiceProvider.overrideWithValue(_DeviceService()),
              registeredDevicesProvider.overrideWith((_) async => const []),
              deviceEmployeesProvider.overrideWith(
                (_) async => empty
                    ? []
                    : const [
                        DeviceEmployee(
                          employeeId: 'kasir',
                          name: 'Kasir Biasa',
                          locked: false,
                        ),
                        DeviceEmployee(
                          employeeId: 'manajer',
                          name: 'Nama Manajer Cabang yang Panjang',
                          locked: false,
                          canSupervise: true,
                        ),
                      ],
              ),
            ],
          );
          addTearDown(container.dispose);
          if (lock) container.read(lockProvider.notifier).lock();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              key: UniqueKey(),
              container: container,
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: child,
              ),
            ),
          );
          await tester.pumpAndSettle();
          return container;
        }

        Future<void> reach(Finder finder, {Finder? scrollable}) async {
          if (!finder.hitTestable().evaluate().isNotEmpty) {
            await tester.scrollUntilVisible(
              finder,
              160,
              scrollable: scrollable ?? find.byType(Scrollable).last,
            );
            await tester.pumpAndSettle();
          }
        }

        Future<void> target(
          Finder finder, {
          bool tap = false,
          bool scroll = true,
        }) async {
          if (scroll) await reach(finder);
          expect(finder, findsOneWidget);
          final targetSize = tester.getSize(finder);
          expect(targetSize.width, greaterThanOrEqualTo(48));
          expect(targetSize.height, greaterThanOrEqualTo(48));
          if (tap) {
            await tester.tap(finder);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        }

        Finder tile(String label) => find.widgetWithText(ListTile, label);
        Finder textButton(String label) =>
            find.widgetWithText(TextButton, label);
        final own = OpenShiftGateState(
          mode: OpenShiftGateMode.hidden,
          ownShift: _shift,
          shift: _shift,
        );
        for (final (gate, label) in [
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.needsOpen),
            'Buka Kasir',
          ),
          (own, 'Tutup Kasir'),
          (
            OpenShiftGateState(
              mode: OpenShiftGateMode.otherCashier,
              shift: _shift,
              canForceClose: true,
              otherCashierName: 'Kasir Cabang Dengan Nama Panjang',
            ),
            'Kasir dipakai Kasir Cabang Dengan Nama Panjang',
          ),
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.registerProblem),
            'Periksa register kasir',
          ),
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.mismatch),
            'Periksa register kasir',
          ),
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.loading),
            'Memuat status kasir…',
          ),
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.error),
            'Status kasir gagal dimuat',
          ),
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.notApplicable),
            null,
          ),
        ]) {
          await show(const Scaffold(body: AppDrawer()), gate);
          if (label != null) await target(tile(label));
          if (gate.canForceClose) await target(tile('Tutup paksa'));
          await target(tile('Kunci layar'));
          await target(tile('Keluar Kasir'));
        }

        for (final (gate, offline, action) in [
          (own, false, 'Tutup Kasir'),
          (own, true, 'Kunci layar'),
          (
            const OpenShiftGateState(mode: OpenShiftGateMode.needsOpen),
            false,
            'Keluar',
          ),
        ]) {
          await show(const Scaffold(body: AppDrawer()), gate, offline: offline);
          if (offline) {
            await reach(tile('Kunci layar'));
            expect(tester.widget<ListTile>(tile('Kunci layar')).onTap, isNull);
          }
          await target(tile('Keluar Kasir'), tap: true);
          await target(
            find.widgetWithText(FilledButton, action),
            scroll: false,
          );
          await target(textButton('Batal'), tap: true, scroll: false);
        }

        for (final empty in [false, true]) {
          await show(
            const LockHost(child: Scaffold(body: Text('Isi sesi'))),
            own,
            lock: true,
            empty: empty,
          );
          await target(textButton('Bukan Pemilik Toko?'), tap: true);
          expect(find.text('Kasir Biasa'), findsNothing);
          if (empty) {
            expect(
              find.text(
                'Tidak ada Manajer atau Pemilik di daftar perangkat ini.',
              ),
              findsOneWidget,
            );
            await target(textButton('Masuk dengan email'), tap: true);
            await target(find.widgetWithText(FilledButton, 'Masuk'));
          } else {
            await target(
              find.widgetWithText(
                OutlinedButton,
                'Nama Manajer Cabang yang Panjang',
              ),
              tap: true,
            );
          }
          await target(textButton('Batal'), tap: true);
          expect(find.text('Isi sesi'), findsNothing);
        }

        await show(
          const DeviceSettingsScreen(),
          const OpenShiftGateState(mode: OpenShiftGateMode.needsOpen),
        );
        await target(tile('Lepaskan perangkat ini'), tap: true);
        expect(
          find.text('Perangkat perlu dihubungkan ulang untuk dipakai lagi.'),
          findsOneWidget,
        );
        await target(
          find.widgetWithText(FilledButton, 'Lepaskan perangkat'),
          scroll: false,
        );
        await target(textButton('Batal'), tap: true, scroll: false);
      });
    }
  }
}
