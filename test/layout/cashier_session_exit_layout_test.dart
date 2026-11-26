import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/widgets/cash_register_actions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/screens/pos/widgets/open_cash_register_popup.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../widgets/branch_navigation_test.dart' show navigationOverrides;

final _open = CashShift(
  id: 'kasir-aktif',
  storeId: 'cabang',
  shiftNumber: 'SH-01',
  status: 'open',
  openingCash: 0,
  openedAt: DateTime(2026, 11, 26, 8),
  isStale: true,
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  for (final size in const [
    Size(360, 800),
    Size(800, 360),
    Size(800, 1280),
    Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Tutup dan Keluar Kasir $size skala $scale', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);

        Future<void> pump(
          Widget child,
          CashRegisterMode mode, {
          bool offline = false,
          bool canClose = true,
        }) async {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                ...navigationOverrides(),
                deviceTokenProvider.overrideWith((_) async => 'perangkat'),
                isOfflineProvider.overrideWithValue(offline),
                cashRegisterStatusProvider.overrideWithValue(
                  CashRegisterStatus(
                    mode,
                    shift: _open,
                    openerName: 'Nama lengkap orang yang membuka laci ini',
                  ),
                ),
                canProvider(Perm.shiftClose).overrideWithValue(canClose),
              ],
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

        for (final canClose in [true, false]) {
          await pump(
            const Scaffold(body: Center(child: OccupiedCashRegisterDialog())),
            CashRegisterMode.openByOther,
            canClose: canClose,
          );
          expect(find.text('Kasir kemarin belum ditutup'), findsOneWidget);
          expect(find.text('Buka Kasir'), findsNothing);
          await target(find.widgetWithText(TextButton, 'Muat ulang'));
          expect(find.textContaining('Laci masih dibuka oleh'), findsOneWidget);
          if (canClose) {
            await target(find.widgetWithText(FilledButton, 'Tutup Kasir'));
          } else {
            expect(find.text('Tutup Kasir'), findsNothing);
            expect(
              find.textContaining('Minta Kasir, Manajer, atau Pemilik'),
              findsOneWidget,
            );
            await target(find.widgetWithText(TextButton, 'Kembali'));
          }
        }

        final exit = Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => confirmCashierExit(context, ref),
              child: const Text('Mulai keluar'),
            ),
          ),
        );
        for (final (mode, offline, action) in [
          (CashRegisterMode.open, false, 'Tutup Kasir'),
          (CashRegisterMode.open, true, 'Kunci layar'),
          (CashRegisterMode.error, false, 'Muat ulang'),
          (CashRegisterMode.closed, false, 'Keluar'),
          (CashRegisterMode.openByOther, false, 'Keluar'),
        ]) {
          await pump(exit, mode, offline: offline);
          await tester.tap(find.text('Mulai keluar'));
          await tester.pumpAndSettle();
          await target(find.widgetWithText(FilledButton, action));
          await target(find.widgetWithText(TextButton, 'Batal'), tap: true);
        }

        await pump(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCloseCashier(context, _open),
                child: const Text('Buka panel'),
              ),
            ),
          ),
          CashRegisterMode.open,
        );
        await tester.tap(find.text('Buka panel'));
        await tester.pumpAndSettle();
        expect(find.text('Tutup Kasir • Pemilik Toko'), findsOneWidget);
        expect(find.text('Buka Kasir'), findsOneWidget);
        expect(find.text('Tutup Kasir'), findsOneWidget);
        expect(find.text('Masukkan PIN untuk verifikasi'), findsOneWidget);
        await target(find.byTooltip('Tutup panel'));
        await target(find.widgetWithText(InkWell, '0'));
        await target(find.byTooltip('Hapus semua'));
        await target(find.byTooltip('Hapus digit'));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Tutup panel'));
        await tester.pumpAndSettle();
        expect(find.text('Tutup Kasir • Pemilik Toko'), findsNothing);

        await pump(const SettingsScreen(), CashRegisterMode.closed);
        await target(find.widgetWithText(ListTile, 'Keluar'), tap: true);
        expect(find.text('Keluar dari akun usaha'), findsOneWidget);
        await target(find.widgetWithText(TextField, 'Kata sandi Pemilik'));
        await target(find.widgetWithText(FilledButton, 'Keluar'));
        await target(find.widgetWithText(TextButton, 'Batal'), tap: true);
      });
    }
  }
}
