import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: 'branch-a', isLoaded: true);
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => [
    Branch.fromJson({
      'id': 'branch-a',
      'name': 'Cabang Utama Dengan Nama Sangat Panjang Bandung',
      'is_active': true,
      'can_manage': true,
    }),
    Branch.fromJson({
      'id': 'branch-b',
      'name': 'Cabang Cimahi Selatan',
      'is_active': true,
      'can_manage': true,
    }),
  ];
}

class _FakeDeviceService implements DeviceService {
  @override
  Future<List<RegisteredDevice>> listDevices() async => [
    RegisteredDevice.fromJson({
      'id': 'dev-1',
      'name': 'Tablet Kasir Pintu Masuk Utama Dengan Nama Panjang',
      'store_id': 'branch-a',
      'store_name': 'Cabang Utama Dengan Nama Sangat Panjang Bandung',
      'last_used_at': '2026-12-02T09:30:00Z',
    }),
    RegisteredDevice.fromJson({
      'id': 'dev-2',
      'name': 'Tablet Kasir Drive Thru',
      'store_id': 'branch-b',
      'store_name': 'Cabang Cimahi Selatan',
    }),
  ];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  const viewports = [
    Size(360, 800),
    Size(1024, 720),
    Size(1280, 800),
  ];

  for (final size in viewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'F3-5 Perangkat pusat ${size.width.toInt()}x${size.height.toInt()} skala $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                currentRoleProvider.overrideWithValue('owner'),
                currentUserIdProvider.overrideWithValue('owner-user'),
                deviceTokenProvider.overrideWith((_) async => null),
                isOfflineProvider.overrideWithValue(false),
                branchesProvider.overrideWith(_Branches.new),
                settingsProvider.overrideWith(_Settings.new),
                deviceServiceProvider.overrideWithValue(_FakeDeviceService()),
              ],
            child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const DeviceSettingsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          _expectTarget(tester, find.byKey(const Key('device-outlet-filter')));
          _expectTarget(
            tester,
            find.byKey(const Key('make-cashier-device-cta')),
          );
          final pairingTitle = find.text('Kode pasang');
          final registeredTitle = find.text('Perangkat terdaftar');
          if (size.width >= 800 && scale < 2.0) {
            expect(
              tester.getTopLeft(pairingTitle).dx,
              lessThan(tester.getTopLeft(registeredTitle).dx),
              reason: 'Tablet skala $scale harus 2 kolom (Kode pasang kiri, Perangkat kanan)',
            );
          } else {
            expect(
              tester.getTopLeft(pairingTitle).dy,
              lessThan(tester.getTopLeft(registeredTitle).dy),
              reason: 'HP / skala 2.0 harus 1 kolom (Kode pasang atas, Perangkat bawah)',
            );
          }
          final firstMenu = find.byType(PopupMenuButton<String>).first;
          await tester.ensureVisible(firstMenu);
          await tester.pumpAndSettle();
          _expectTarget(tester, firstMenu);
          await tester.tap(firstMenu);
          await tester.pumpAndSettle();
          expect(find.text('Buka blokir'), findsNothing);
          _expectTarget(
            tester,
            find.widgetWithText(PopupMenuItem<String>, 'Cabut perangkat'),
          );
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
