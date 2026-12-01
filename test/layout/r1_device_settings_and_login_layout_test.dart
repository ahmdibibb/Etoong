import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: 'store');
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store',
      organizationId: 'org',
      organizationName: 'Usaha Panjang untuk Uji Tata Letak',
      name: 'Cabang Utama',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class _Devices implements DeviceService {
  @override
  Future<List<RegisteredDevice>> listDevices() async => const [];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: finder.toString());
  expect(size.height, greaterThanOrEqualTo(48), reason: finder.toString());
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [
    Size(360, 800),
    Size(1024, 720),
    Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'R1 Perangkat & Login perangkat ${size.width}x${size.height} skala $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          // 1. Pengaturan > Perangkat (HP Pemilik tanpa token)
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentRoleProvider.overrideWithValue('owner'),
                canProvider(Perm.storeSettings).overrideWithValue(true),
                settingsProvider.overrideWith(_Settings.new),
                isOfflineProvider.overrideWithValue(false),
                branchesProvider.overrideWith(_Branches.new),
                deviceServiceProvider.overrideWithValue(_Devices()),
                deviceTokenProvider.overrideWith((_) async => null),
                currentUserIdProvider.overrideWithValue('pemilik-uji'),
                cashRegisterStatusProvider.overrideWithValue(
                  const CashRegisterStatus(CashRegisterMode.closed),
                ),
                authorizedRegistersProvider.overrideWith((_) async => const []),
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
          expect(tester.takeException(), isNull, reason: 'DeviceSettingsScreen');
          final makeCashierText = find.text(
            'Jadikan perangkat ini kasir outlet',
          );
          await tester.scrollUntilVisible(makeCashierText, 180);
          await tester.pumpAndSettle();
          _expectTarget(
            tester,
            find.ancestor(
              of: makeCashierText,
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          );

          // 2. /device-login daftar karyawan kosong
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isOfflineProvider.overrideWithValue(false),
                deviceRosterProvider.overrideWith(
                  (_) async => (
                    storeId: 'store',
                    employees: const <DeviceEmployee>[],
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
          expect(tester.takeException(), isNull, reason: 'DeviceLogin empty');
          _expectTarget(
            tester,
            find.widgetWithText(
              TextButton,
              'Apakah Anda Pemilik? Lepas perangkat',
            ),
          );
        },
      );
    }
  }
}
