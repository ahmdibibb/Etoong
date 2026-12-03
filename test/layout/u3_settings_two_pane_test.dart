import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/attendance/screens/attendance_screen.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/widgets/device_pairing_codes_section.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/registers/screens/register_management_screen.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/settings/receipt_display_settings_screen.dart';
import 'package:etoong/screens/settings/sheets/bank_account_sheet.dart';
import 'package:etoong/screens/settings/tax_settings_screen.dart';
import 'package:etoong/screens/settings/widgets/setting_item_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

const _sizes = [Size(360, 800), Size(1024, 720), Size(1280, 800)];
final _left = find.byKey(const ValueKey('settings-navigation'));
final _right = find.byKey(const ValueKey('settings-detail'));

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

Future<GoRouter> _pumpSettings(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  double scale = 1,
  String role = StoreRole.owner,
  bool outlet = false,
  String url = '/settings',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...mainNavigationOverrides(role: role),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      teamListProvider.overrideWith(_Team.new),
    ],
  );
  if (outlet && role == StoreRole.owner) {
    container.read(workspaceProvider.notifier).enterOutlet();
  }
  final router = container.read(routerProvider);
  router.go(url);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _tile(String title) => find.widgetWithText(SettingItemTile, title);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final size in _sizes) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final workspace in ['pusat', 'outlet', 'manajer']) {
        testWidgets('$workspace $size × $scale', (tester) async {
          final owner = workspace != 'manajer';
          final pusat = workspace == 'pusat';
          await _pumpSettings(
            tester,
            size: size,
            scale: scale,
            role: owner ? StoreRole.owner : StoreRole.manager,
            outlet: !pusat,
          );
          final twoPane =
              size.width == 1024 && scale == 1 ||
              size.width == 1280 && scale < 2;
          final groups = pusat
              ? ['PROFIL USAHA', 'PERANGKAT', 'TIM & HAK AKSES', 'AKUN & SESI']
              : [
                  'OPERASIONAL TOKO',
                  'PERANGKAT KASIR',
                  'TIM & PRESENSI',
                  'AKUN & SESI',
                ];
          var previousY = -double.infinity;
          for (final group in groups) {
            final heading = find.byWidgetPredicate(
              (widget) =>
                  widget is Text &&
                  (widget.data == group ||
                      widget.data?.startsWith('$group · ') == true),
            );
            expect(heading, findsOneWidget);
            final y = tester.getTopLeft(heading).dy;
            expect(y, greaterThan(previousY), reason: group);
            previousY = y;
          }
          final surface = find.byKey(const ValueKey('settings-surface'));
          expect(surface, findsOneWidget);
          expect(
            find.descendant(of: surface, matching: find.byType(Card)),
            findsNothing,
          );
          final list = twoPane
              ? find.descendant(
                  of: _left,
                  matching: find.byType(SettingItemTile),
                )
              : find.byType(SettingItemTile);
          expect(_right, twoPane ? findsOneWidget : findsNothing);
          if (twoPane) {
            expect(
              find.descendant(
                of: surface,
                matching: find.byType(VerticalDivider),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(of: _right, matching: find.byType(Divider)),
              findsAtLeastNWidgets(1),
            );
            expect(
              find.descendant(
                of: _left,
                matching: find.byIcon(Icons.check_rounded),
              ),
              findsOneWidget,
            );
          }
          for (final element in list.evaluate()) {
            final bounds = (element.renderObject! as RenderBox).size;
            expect(bounds.width, greaterThanOrEqualTo(48));
            expect(bounds.height, greaterThanOrEqualTo(48));
          }
          final logout = find.widgetWithText(ListTile, 'Keluar');
          if (owner) {
            expect(tester.getSize(logout).height, greaterThanOrEqualTo(48));
            if (twoPane) {
              final footerY = tester.getBottomLeft(logout).dy;
              await tester.ensureVisible(find.text('AKUN & SESI'));
              await tester.pumpAndSettle();
              expect(
                tester.getTopLeft(logout).dy,
                greaterThan(tester.getTopLeft(find.text('AKUN & SESI')).dy),
              );
              expect(
                tester.getBottomLeft(logout).dy,
                closeTo(tester.getBottomLeft(_left).dy, 1),
              );
              expect(tester.getBottomLeft(logout).dy, footerY);
            } else {
              expect(tester.getTopLeft(logout).dy, greaterThan(previousY));
            }
          } else {
            expect(logout, findsNothing);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets(
    'Query dipakai, pindah isi tanpa push, pilihan bertahan saat rotasi',
    (tester) async {
      final router = await _pumpSettings(
        tester,
        url: '/settings?item=karyawan',
      );
      expect(
        find.descendant(
          of: _right,
          matching: find.byKey(const Key('team-add')),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(_tile('Karyawan')).flagsCollection.isSelected.name,
        'isTrue',
      );
      expect(router.canPop(), isFalse);
      await _tap(tester, _tile('Nama usaha'));
      expect(
        find.descendant(of: _right, matching: find.byType(TextFormField)),
        findsOneWidget,
      );
      expect(router.state.uri.toString(), '/settings?item=nama-usaha');
      expect(
        tester.getSemantics(_tile('Nama usaha')).flagsCollection.isSelected.name,
        'isTrue',
      );
      expect(router.canPop(), isFalse);
      tester.view.physicalSize = _sizes.first;
      await tester.pumpAndSettle();
      expect(_right, findsNothing);
      tester.view.physicalSize = _sizes.last;
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: _right, matching: find.byType(TextFormField)),
        findsOneWidget,
      );
    },
  );

  for (final invalid in ['tidak-dikenal', 'pajak']) {
    testWidgets('Query $invalid kembali ke item pertama pemilik pusat', (
      tester,
    ) async {
      await _pumpSettings(tester, url: '/settings?item=$invalid');
      expect(
        find.descendant(of: _right, matching: find.byType(TextFormField)),
        findsOneWidget,
      );
    });
  }

  testWidgets('Draft menahan pilihan lain dan keluar dari Pengaturan', (
    tester,
  ) async {
    final router = await _pumpSettings(tester);
    await tester.enterText(
      find.byType(TextFormField),
      'Nama yang belum disimpan',
    );
    await _tap(tester, _tile('Perangkat & kode pasang'));
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await _tap(tester, find.text('Batal'));
    expect(find.text('Nama yang belum disimpan'), findsOneWidget);
    router.go('/business');
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await _tap(tester, find.text('Batal'));
    expect(_right, findsOneWidget);
    await _tap(tester, _tile('Karyawan'));
    await _tap(tester, find.text('Buang'));
    expect(router.state.uri.queryParameters['item'], 'karyawan');
    expect(find.text('Nama yang belum disimpan'), findsNothing);
  });

  testWidgets('HP tetap membuka dialog nama dan push layar Karyawan', (
    tester,
  ) async {
    final router = await _pumpSettings(tester, size: _sizes.first);
    await _tap(tester, _tile('Nama usaha'));
    expect(find.widgetWithText(AlertDialog, 'Ubah nama usaha'), findsOneWidget);
    await _tap(tester, find.text('Batal'));
    await _tap(tester, _tile('Karyawan'));
    expect(router.state.uri.path, '/settings/karyawan');
    expect(router.canPop(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Buang menghapus draf meski konfirmasi Keluar dibatalkan', (
    tester,
  ) async {
    await _pumpSettings(tester);
    await tester.enterText(find.byType(TextFormField), 'Draf sebelum keluar');
    await _tap(tester, find.widgetWithText(ListTile, 'Keluar'));
    await _tap(tester, find.text('Buang'));
    expect(find.text('Keluar Kasir'), findsOneWidget);
    await _tap(tester, find.text('Batal'));
    expect(find.text('Draf sebelum keluar'), findsNothing);
    expect(find.text('Usaha Uji'), findsOneWidget);
  });

  testWidgets(
    'Panel outlet memakai layar yang sama tanpa Scaffold dan membuang draft rekening',
    (tester) async {
      final router = await _pumpSettings(tester, outlet: true, scale: 1.5);
      for (final (label, screen) in <(String, Type)>[
        ('Pajak & Biaya', TaxSettingsScreen),
        ('Format Struk', ReceiptDisplaySettingsScreen),
        ('Register kasir', RegisterManagementScreen),
        ('Perangkat ini', ThisDeviceSettingsScreen),
        ('Presensi Karyawan', AttendanceScreen),
        ('Rekening Transfer', BankAccountSheet),
      ]) {
        await _tap(tester, _tile(label));
        expect(
          find.descendant(of: _right, matching: find.byType(screen)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: _right, matching: find.byType(Scaffold)),
          findsNothing,
        );
        expect(router.state.uri.path, '/settings');
        expect(tester.takeException(), isNull);
      }
      await tester.enterText(
        find.descendant(of: _right, matching: find.byType(TextField)).first,
        'Bank Uji',
      );
      await _tap(tester, _tile('Printer Thermal'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await _tap(tester, find.text('Buang'));
      expect(find.widgetWithText(FilledButton, 'Atur printer'), findsOneWidget);
      expect(router.state.uri.queryParameters['item'], 'printer-thermal');
    },
  );

  testWidgets('Panel Perangkat pusat tidak membuat rute atau AppBar baru', (
    tester,
  ) async {
    final router = await _pumpSettings(
      tester,
      size: _sizes[1],
      url: '/settings?item=perangkat',
    );
    expect(
      find.descendant(of: _right, matching: find.byType(DeviceSettingsScreen)),
      findsOneWidget,
    );
    final pairingSection = tester.widget<DevicePairingCodesSection>(
      find.descendant(
        of: _right,
        matching: find.byType(DevicePairingCodesSection),
      ),
    );
    expect(pairingSection.embedded, isTrue);
    expect(
      find.descendant(of: _right, matching: find.byType(AppBar)),
      findsNothing,
    );
    expect(router.canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
