import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/cash_shift_report.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/widgets/opening_cash_sheet.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/features/rekap_kas/widgets/cash_in_out_sheet.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/screens/pos/widgets/open_cash_register_popup.dart';
import 'package:etoong/screens/reports/widgets/close_report_history_tile.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/branch_navigation_test.dart' show navigationOverrides;

const _register = Register(
  id: 'laci-a',
  storeId: 'store-a',
  code: 'REG-01',
  name: 'Laci Utama Cabang dengan Nama Panjang',
  isActive: true,
);

CashShift _shift({bool open = true}) => CashShift(
  id: 'kasir-a',
  storeId: 'store-a',
  registerId: _register.id,
  shiftNumber: 'SH-001',
  status: open ? 'open' : 'closed',
  openingCash: 0,
  openedAt: DateTime.utc(2026, 11, 25),
  closedAt: open ? null : DateTime.utc(2026, 11, 26),
  isStale: open,
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [
    Size(360, 800),
    Size(800, 360),
    Size(800, 1280),
    Size(1280, 800),
  ]) {
    for (final scale in const [1.0, 1.5, 2.0]) {
      testWidgets('Laci bersama ${size.width}x${size.height}, teks $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);

        Future<void> show(
          Widget child, {
          bool manage = true,
          CashRegisterStatus? status,
        }) async {
          final container = ProviderContainer(
            retry: (_, _) => null,
            overrides: [
              ...navigationOverrides(),
              isOfflineProvider.overrideWithValue(false),
              canProvider(Perm.storeSettings).overrideWithValue(manage),
              canProvider(Perm.shiftManage).overrideWithValue(manage),
              canProvider(Perm.posSell).overrideWithValue(true),
              deviceTokenProvider.overrideWith((_) async => 'perangkat-uji'),
              registeredDevicesProvider.overrideWith((_) async => const []),
              authorizedRegistersProvider.overrideWith(
                (_) async => [_register],
              ),
              if (status != null)
                cashRegisterStatusProvider.overrideWithValue(status),
            ],
          );
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              key: UniqueKey(),
              container: container,
              child: MaterialApp(
                builder: (context, body) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: body!,
                ),
                home: child,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        Future<void> target(Finder finder, {bool tap = false}) async {
          expect(finder, findsOneWidget);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          final dimensions = tester.getSize(finder);
          expect(dimensions.width, greaterThanOrEqualTo(48));
          expect(dimensions.height, greaterThanOrEqualTo(48));
          if (tap) {
            await tester.tap(finder);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        }

        await show(
          const Scaffold(body: OpenCashRegisterPopup(register: _register)),
        );
        await target(find.widgetWithText(FilledButton, 'Buka Kasir'));
        await target(
          find.widgetWithText(TextButton, 'Isi modal awal'),
          tap: true,
        );
        expect(find.byType(OpeningCashSheet), findsOneWidget);
        expect(find.text('Nominal terlalu besar.'), findsNothing);
        await target(find.widgetWithText(FilledButton, 'Buka Kasir').last);

        final stale = CashRegisterStatus(
          CashRegisterMode.open,
          shift: _shift(),
          register: _register,
        );
        await show(Scaffold(body: CashRegisterNotice(status: stale)));
        expect(find.text('Kasir kemarin belum ditutup'), findsOneWidget);
        await target(find.widgetWithText(TextButton, 'Tutup Kasir'));

        const noActive = CashRegisterStatus(CashRegisterMode.noActive);
        for (final manage in [true, false]) {
          await show(
            const Scaffold(body: CashRegisterNotice(status: noActive)),
            manage: manage,
          );
          expect(
            find.text(
              manage
                  ? 'Belum ada laci aktif di cabang ini.'
                  : 'Belum ada laci aktif. Hubungi Pemilik atau Manajer.',
            ),
            findsOneWidget,
          );
          expect(find.byType(OpenCashRegisterPopup), findsNothing);
          if (manage) {
            await target(find.widgetWithText(TextButton, 'Kelola laci'));
          } else {
            expect(find.text('Kelola laci'), findsNothing);
          }
        }

        await show(const Scaffold(body: AppDrawer()), status: stale);
        await tester.scrollUntilVisible(find.text('Keluar Kasir'), 160);
        await target(find.widgetWithText(ListTile, 'Keluar Kasir'), tap: true);
        expect(
          find.textContaining('Tutup kasir dulu sebelum keluar.'),
          findsOneWidget,
        );
        await target(find.widgetWithText(TextButton, 'Batal'), tap: true);

        for (final type in ['cash_in', 'cash_out']) {
          await show(
            Scaffold(
              body: CashInOutSheet(shift: _shift(), type: type),
            ),
          );
          expect(
            find.text(type == 'cash_in' ? 'Kas masuk' : 'Kas keluar'),
            findsOneWidget,
          );
          await target(find.widgetWithText(FilledButton, 'Simpan'));
        }

        await show(
          Scaffold(
            body: SingleChildScrollView(
              child: CloseReportHistoryTile(
                shift: CashShiftReport.fromJson({
                  'shift_id': 'kasir-a',
                  'store_id': 'store-a',
                  'store_name': _register.name,
                  'register_id': _register.id,
                  'register_code': _register.code,
                  'opened_by_name': 'Nama pembuka laci yang panjang',
                  'opened_at': '2026-11-25T00:00:00Z',
                  'closed_by_name': 'Nama penutup laci yang panjang',
                  'closed_at': '2026-11-26T00:00:00Z',
                  'status': 'closed',
                  'opening_cash': 0,
                  'closing_cash': 500000,
                  'cash_difference': -100000,
                }),
                showOutlet: true,
                onTap: () {},
              ),
            ),
          ),
        );
        await target(find.byType(InkWell).first);
        expect(find.textContaining('Ditutup '), findsOneWidget);
        expect(find.text('Laci REG-01'), findsOneWidget);
        expect(find.text('Kurang Rp 100.000'), findsOneWidget);
        expect(find.textContaining('SH-'), findsNothing);

        await show(const ThisDeviceSettingsScreen());
        await target(
          find.byKey(const ValueKey('anchored-select-trigger')),
          tap: true,
        );
        expect(find.text('Pilih laci perangkat ini'), findsNothing);
        await target(find.widgetWithText(MenuItemButton, _register.name).last);
      });
    }
  }
}
