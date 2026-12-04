import 'dart:io';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_pairing_code_entry_screen.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/widgets/device_pairing_codes_section.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/auth/onboarding_screen.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

const _evidenceFont = String.fromEnvironment('H5B_SCREENSHOT_FONT');
const _longOutlet = 'Cabang Jalan Merdeka Barat dekat Pintu Utama Pasar Kota';

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'main',
      organizationId: 'org',
      organizationName: 'Kedai Etoong',
      name: 'Cabang Pasar Kota',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
    Branch(
      id: 'outlet',
      organizationId: 'org',
      organizationName: 'Kedai Etoong',
      name: 'Cabang Jalan Merdeka',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: false,
      canManage: true,
    ),
  ];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: 'main');
}

class _ReloadingAccess extends StoreAccessNotifier {
  static const owner = StoreAccess(
    role: StoreRole.owner,
    permissions: {Perm.storeSettings},
  );

  @override
  Future<StoreAccess> build() async => owner;

  void reload() {
    state = const AsyncData(StoreAccess.empty);
    state = const AsyncLoading();
  }

  void finish() => state = const AsyncData(owner);
}

class _Devices implements DeviceService {
  final expires = DateTime.utc(2026, 12, 8, 5, 15);
  String? pairingStore;

  @override
  Future<List<RegisteredDevice>> listDevices() async => [
    RegisteredDevice.fromJson({
      'id': 'tablet-utama',
      'name': 'Tablet Kasir Utama',
      'store_id': 'main',
      'store_name': 'Cabang Pasar Kota',
    }),
    RegisteredDevice.fromJson({
      'id': 'tablet-outlet',
      'name': 'Tablet Kasir Dekat Pintu Masuk',
      'store_id': 'outlet',
      'store_name': _longOutlet,
    }),
  ];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async => [
    PairingCode(
      id: 'existing',
      createdAt: expires.subtract(const Duration(days: 2)),
      expiresAt: expires,
    ),
  ];

  @override
  Future<CreatedPairingCode> createPairingCode(
    String storeId,
    String password,
  ) async {
    pairingStore = storeId;
    return (id: 'new', code: 'ABC-DEF', expiresAt: expires, storeId: storeId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _target(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
    if (const bool.fromEnvironment('H5B_SCREENSHOTS')) {
      const mono = String.fromEnvironment('H5B_SCREENSHOT_MONOSPACE');
      for (final (family, path) in [
        ('PairingEvidenceSans', _evidenceFont),
        ('monospace', mono),
      ]) {
        if (path.isNotEmpty) {
          final bytes = await File(path).readAsBytes();
          await (FontLoader(
            family,
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        }
      }
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  const sizes = [
    Size(360, 800),
    Size(393, 851),
    Size(1024, 720),
    Size(1280, 800),
  ];
  for (final size in sizes) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('pasang perangkat ${size.width}×${size.height}, skala $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final router = GoRouter(
          initialLocation: '/onboarding',
          routes: [
            GoRoute(
              path: '/onboarding',
              builder: (_, _) => const OnboardingScreen(),
            ),
            GoRoute(
              path: '/device-pair',
              builder: (_, _) => const DevicePairingCodeEntryScreen(),
            ),
            GoRoute(
              path: '/settings/perangkat',
              builder: (_, state) => DeviceSettingsScreen(
                initialPairingBranchId:
                    state.uri.queryParameters['pairingBranch'],
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        final appTheme = AppTheme.lightTheme;
        final theme = _evidenceFont.isEmpty
            ? appTheme
            : appTheme.copyWith(
                textTheme: appTheme.textTheme.apply(
                  fontFamily: 'PairingEvidenceSans',
                ),
                primaryTextTheme: appTheme.primaryTextTheme.apply(
                  fontFamily: 'PairingEvidenceSans',
                ),
                appBarTheme: appTheme.appBarTheme.copyWith(
                  titleTextStyle: appTheme.appBarTheme.titleTextStyle?.copyWith(
                    fontFamily: 'PairingEvidenceSans',
                  ),
                ),
              );
        final devices = _Devices();
        final access = _ReloadingAccess();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isOfflineProvider.overrideWithValue(false),
              currentUserIdProvider.overrideWithValue('owner'),
              profileProvider.overrideWith((_) async => null),
              storeAccessProvider.overrideWith(() => access),
              deviceServiceProvider.overrideWithValue(devices),
              deviceTokenProvider.overrideWith((_) async => null),
              branchesProvider.overrideWith(_Branches.new),
              authorizedRegistersProvider.overrideWith((_) async => []),
              settingsProvider.overrideWith(_Settings.new),
              canProvider(Perm.storeSettings).overrideWithValue(true),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: theme,
              builder: (context, child) => RepaintBoundary(
                key: const Key('pairing-screenshot'),
                child: MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final button in [
          find.byType(ElevatedButton),
          find.byType(OutlinedButton),
          find.widgetWithText(TextButton, 'Punya kode pasang?'),
        ]) {
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          _target(tester, button);
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Punya kode pasang?'));
        await tester.pumpAndSettle();
        final input = find.byKey(const Key('pairing-code-input'));
        _target(tester, input);
        _target(
          tester,
          find.ancestor(
            of: find.text('Tempel'),
            matching: find.byWidgetPredicate((widget) => widget is TextButton),
          ),
        );
        await tester.enterText(input, 'abc-def');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        _target(tester, find.widgetWithText(FilledButton, 'Pasang'));
        expect(tester.takeException(), isNull);

        Future<void> snapshot(String screen) async {
          if (!const bool.fromEnvironment('H5B_SCREENSHOTS') ||
              scale != 1 ||
              size.width == 393 ||
              size.width > size.height) {
            return;
          }
          final device = size.width == 360 ? 'hp' : 'tablet';
          await expectLater(
            find.byKey(const Key('pairing-screenshot')),
            matchesGoldenFile(
              '../../.dart_tool/h5b-screenshots/$screen-$device.png',
            ),
          );
        }

        await snapshot('isi-kode');
        router.go('/settings/perangkat?pairingBranch=');
        await tester.pumpAndSettle();
        expect(find.byType(DropdownButton<int>), findsNothing);
        expect(find.text('Laci perangkat ini'), findsNothing);
        expect(find.text('Cabang Pasar Kota'), findsWidgets);
        final outlet = find.text(_longOutlet);
        await tester.ensureVisible(outlet);
        await tester.pumpAndSettle();
        expect(outlet.hitTestable(), findsOneWidget);
        final tablet = find.widgetWithText(
          ListTile,
          'Tablet Kasir Dekat Pintu Masuk',
        );
        final menu = find.descendant(
          of: tablet,
          matching: find.byType(PopupMenuButton<String>),
        );
        await tester.ensureVisible(menu);
        await tester.pumpAndSettle();
        expect(menu.hitTestable(), findsOneWidget);
        _target(tester, menu);
        await tester.tap(menu);
        await tester.pumpAndSettle();
        // U13: menu titik tiga hanya berisi "Cabut perangkat" (Buka blokir dihapus).
        expect(find.text('Buka blokir'), findsNothing);
        final revokeMenu = find.widgetWithText(
          PopupMenuItem<String>,
          'Cabut perangkat',
        );
        _target(tester, revokeMenu);
        await tester.tap(revokeMenu);
        await tester.pumpAndSettle();
        _target(tester, find.widgetWithText(FilledButton, 'Cabut perangkat'));
        final cancel = find.widgetWithText(TextButton, 'Batal');
        _target(tester, cancel);
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        final create = find.widgetWithText(FilledButton, 'Buat kode pasang');
        await tester.scrollUntilVisible(create, 140);
        _target(tester, create);
        expect(tester.widget<FilledButton>(create).onPressed, isNull);
        final pairingSection = find.byType(DevicePairingCodesSection);
        final originalSection = tester.state(pairingSection);
        final branchTrigger = find.descendant(
          of: pairingSection,
          matching: find.byKey(const ValueKey('anchored-select-trigger')),
        );
        final initialSelect = find.descendant(
          of: pairingSection,
          matching: find.byType(AnchoredSelect<String>),
        );
        expect(
          tester.widget<AnchoredSelect<String>>(initialSelect).value,
          isNull,
        );
        expect(find.text('Pilih outlet'), findsOneWidget);

        access.reload();
        await tester.pump();
        expect(
          find.text('Hanya Pemilik yang dapat mengelola perangkat.'),
          findsNothing,
        );
        expect(pairingSection, findsOneWidget);
        expect(tester.state(pairingSection), same(originalSection));
        expect(
          tester.widget<AnchoredSelect<String>>(initialSelect).value,
          isNull,
        );
        expect(find.text('Pilih outlet'), findsOneWidget);
        expect(tester.widget<FilledButton>(create).onPressed, isNull);
        _target(tester, create);
        _target(tester, branchTrigger);
        expect(tester.takeException(), isNull);

        access.finish();
        await tester.pumpAndSettle();
        expect(tester.state(pairingSection), same(originalSection));

        final refresh = find.widgetWithText(TextButton, 'Segarkan');
        if (size.width > size.height) {
          expect(refresh, findsNWidgets(2));
          for (final button in [refresh.first, refresh.last]) {
            await tester.ensureVisible(button);
            _target(tester, button);
          }
        } else {
          expect(refresh, findsNothing);
          expect(find.byType(RefreshIndicator), findsOneWidget);
        }
        await tester.ensureVisible(branchTrigger);
        await tester.pumpAndSettle();
        _target(tester, branchTrigger);
        await tester.tap(branchTrigger);
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(MenuItemButton, 'Cabang Pasar Kota'),
        );
        await tester.pumpAndSettle();
        final revoke = find.widgetWithText(TextButton, 'Cabut');
        await tester.scrollUntilVisible(revoke, 140);
        _target(tester, revoke);
        expect(find.textContaining('Berlaku sampai'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(branchTrigger);
        await tester.pumpAndSettle();
        await tester.tap(branchTrigger);
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(MenuItemButton, 'Cabang Jalan Merdeka'),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(create);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text('Pilih cabang'), findsNothing);
        await tester.enterText(find.byType(TextField), 'kata-sandi-uji');
        await tester.pump();
        final confirm = find.widgetWithText(FilledButton, 'Buat kode');
        _target(tester, confirm);
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(find.text('ABC-DEF'), findsOneWidget);
        for (final line in [
          '1. Di perangkat baru, buka aplikasi Etoong.',
          '2. Di layar awal atau layar Masuk, ketuk "Punya kode pasang?".',
          '3. Masukkan kode ini sebelum batas berlaku.',
          'Perangkat yang sudah masuk ke usaha harus dilepas dulu lewat Pengaturan › Keluar.',
        ]) {
          final step = find.text(line);
          expect(step, findsOneWidget);
          await tester.ensureVisible(step);
          await tester.pumpAndSettle();
          expect(step.hitTestable(), findsOneWidget);
        }
        for (final label in ['Salin', 'Bagikan']) {
          _target(tester, find.widgetWithText(TextButton, label));
        }
        final done = find.widgetWithText(FilledButton, 'Selesai');
        _target(tester, done);
        expect(tester.takeException(), isNull);
        await snapshot('hasil-kode');
        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(find.text('ABC-DEF'), findsNothing);

        router.go('/settings/perangkat?pairingBranch=outlet');
        await tester.pumpAndSettle();
        final pairingSelect = find.descendant(
          of: pairingSection,
          matching: find.byType(AnchoredSelect<String>),
        );
        final preselectedTrigger = find.descendant(
          of: pairingSelect,
          matching: find.byKey(const ValueKey('anchored-select-trigger')),
        );
        _target(tester, preselectedTrigger);
        expect(
          tester.widget<AnchoredSelect<String>>(pairingSelect).value,
          'outlet',
        );
        _target(tester, create);
        await tester.ensureVisible(create);
        await tester.pumpAndSettle();
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text('Pilih cabang'), findsNothing);
        expect(find.text('Cabang: Cabang Jalan Merdeka'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'kata-sandi-uji');
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(devices.pairingStore, 'outlet');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
