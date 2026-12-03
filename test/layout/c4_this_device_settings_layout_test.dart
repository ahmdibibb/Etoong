import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const _viewports = [
  Size(360, 800),
  Size(1024, 720),
  Size(1280, 800),
];

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: 'outlet', autoLockMinutes: 5);
}

class _SelectedReg extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => const Register(
    id: 'reg-1',
    storeId: 'outlet',
    code: 'KSR-01',
    name: 'Meja Kasir Depan dengan Nama Panjang',
    isActive: true,
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final role in [StoreRole.manager, StoreRole.owner]) {
    for (final size in _viewports) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          'C4 Perangkat ini ($role) tanpa overflow ${size.width}x${size.height} x $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final perms = Perm.rolePermissions[role]!.toSet();
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  currentRoleProvider.overrideWithValue(role),
                  canProvider(Perm.posSell).overrideWithValue(perms.contains(Perm.posSell)),
                  canProvider(Perm.shiftManage).overrideWithValue(perms.contains(Perm.shiftManage)),
                  canProvider(Perm.storeSettings).overrideWithValue(perms.contains(Perm.storeSettings)),
                  isOfflineProvider.overrideWithValue(false),
                  deviceTokenProvider.overrideWith((_) async => role == StoreRole.manager ? 'tok' : null),
                  currentUserIdProvider.overrideWithValue('user-1'),
                  settingsProvider.overrideWith(_Settings.new),
                  authorizedRegistersProvider.overrideWith(
                    (_) async => const [
                      Register(
                        id: 'reg-1',
                        storeId: 'outlet',
                        code: 'KSR-01',
                        name: 'Meja Kasir Depan dengan Nama Panjang',
                        isActive: true,
                      ),
                    ],
                  ),
                  selectedRegisterProvider.overrideWith(_SelectedReg.new),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const ThisDeviceSettingsScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.text('Perangkat ini'), findsOneWidget);
            expect(find.text('Laci perangkat ini'), findsOneWidget);
            expect(find.text('Kunci otomatis'), findsOneWidget);
            if (role == StoreRole.manager) {
              expect(find.text('Diatur Pemilik'), findsOneWidget);
              expect(find.byType(DropdownButton<int>), findsNothing);
            } else {
              expect(find.byType(DropdownButton<int>), findsOneWidget);
            }

            final laciTile = tester.getSize(
              find.byKey(const ValueKey('anchored-select-trigger')),
            );
            expect(laciTile.height, greaterThanOrEqualTo(48));
            expect(laciTile.width, greaterThanOrEqualTo(48));
          },
        );
      }
    }
  }
}
