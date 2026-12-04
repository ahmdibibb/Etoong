import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/widgets/device_pairing_codes_section.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

class _RecordingDeviceService implements DeviceService {
  String? lastCreatedBranchId;
  String? lastPassword;

  @override
  Future<CreatedPairingCode> createPairingCode(
    String storeId,
    String password,
  ) async {
    lastCreatedBranchId = storeId;
    lastPassword = password;
    return (
      id: 'code-1',
      storeId: storeId,
      code: '123456',
      expiresAt: DateTime.utc(2026, 12, 4),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MutableSelectedRegisterNotifier extends SelectedRegisterNotifier {
  Register? current;

  @override
  Future<Register?> build() async => current;

  @override
  Future<void> select(Register? register) async {
    current = register;
    state = AsyncValue.data(register);
  }
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('AnchoredSelect perilaku dasar', () {
    testWidgets(
      'UI-5 bidang aktif putih dengan garis outlined dan kontras AA',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Column(
                children: [
                  for (final enabled in [true, false])
                    AnchoredSelect<String>(
                      label: 'Cabang',
                      value: null,
                      enabled: enabled,
                      placeholder: enabled ? 'Pilih outlet' : 'Memuat outlet',
                      options: const [
                        AnchoredSelectOption(value: 'a', label: 'Utama'),
                      ],
                      onChanged: (_) {},
                    ),
                ],
              ),
            ),
          ),
        );
        Material surfaceFor(String label) => tester.widget(
          find
              .ancestor(of: find.text(label), matching: find.byType(Material))
              .first,
        );
        final active = surfaceFor('Pilih outlet');
        expect(active.color, Colors.white);
        final border = active.shape! as RoundedRectangleBorder;
        expect(border.side.width, 1);
        expect(border.borderRadius, BorderRadius.circular(AppTheme.radiusSm));
        final foreground = tester
            .widget<Text>(find.text('Pilih outlet'))
            .style!
            .color!;
        expect(
          1.05 / (foreground.computeLuminance() + 0.05),
          greaterThanOrEqualTo(4.5),
        );
        expect(surfaceFor('Memuat outlet').color, isNot(active.color));
      },
    );

    testWidgets(
      'menu muncul tepat di bawah kolom dengan lebar sama, penanda terpilih, dan onChanged dipanggil',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        String? selected = 'b';
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: StatefulBuilder(
                  builder: (context, setState) => AnchoredSelect<String>(
                    label: 'Outlet',
                    value: selected,
                    placeholder: 'Pilih outlet',
                    options: const [
                      AnchoredSelectOption(
                        value: 'a',
                        label: 'Outlet Kemang',
                        subtitle: 'Aktif',
                      ),
                      AnchoredSelectOption(
                        value: 'b',
                        label: 'Outlet Menteng',
                        subtitle: 'Utama',
                      ),
                      AnchoredSelectOption(
                        value: 'c',
                        label: 'Outlet Senopati',
                      ),
                    ],
                    onChanged: (next) => setState(() => selected = next),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final trigger = find.byKey(const ValueKey('anchored-select-trigger'));
        final triggerRect = tester.getRect(trigger);
        expect(triggerRect.height, greaterThanOrEqualTo(48));

        await tester.tap(trigger);
        await tester.pumpAndSettle();

        // Penanda pilihan aktif & subtitle tampil dalam menu.
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        expect(find.text('Aktif'), findsOneWidget);

        final menuSurface = find
            .ancestor(
              of: find.byType(MenuItemButton).first,
              matching: find.byType(Material),
            )
            .first;
        final menuRect = tester.getRect(menuSurface);
        expect(menuRect.top, greaterThanOrEqualTo(triggerRect.bottom - 1));
        expect(menuRect.top, lessThanOrEqualTo(triggerRect.bottom + 24));
        expect(menuRect.left, moreOrLessEquals(triggerRect.left, epsilon: 1.0));
        expect(
          menuRect.width,
          moreOrLessEquals(triggerRect.width, epsilon: 1.0),
        );

        await tester.tap(find.text('Outlet Senopati').last);
        await tester.pumpAndSettle();

        expect(selected, 'c');
        expect(find.byType(MenuItemButton), findsNothing);
      },
    );

    testWidgets('nonaktif tidak membuka menu dan mendukung navigasi keyboard', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                AnchoredSelect<String>(
                  key: const ValueKey('disabled-select'),
                  label: 'Cabang',
                  value: null,
                  placeholder: 'Memuat cabang',
                  enabled: false,
                  options: const [
                    AnchoredSelectOption(value: 'a', label: 'Kemang'),
                  ],
                  onChanged: (v) => picked = v,
                ),
                AnchoredSelect<String>(
                  key: const ValueKey('keyboard-select'),
                  label: 'Laci',
                  value: 'l1',
                  options: const [
                    AnchoredSelectOption(value: 'l1', label: 'Laci 1'),
                    AnchoredSelectOption(value: 'l2', label: 'Laci 2'),
                  ],
                  onChanged: (v) => picked = v,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('disabled-select')));
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNothing);
      expect(picked, isNull);

      final keyboardTrigger = find.descendant(
        of: find.byKey(const ValueKey('keyboard-select')),
        matching: find.byKey(const ValueKey('anchored-select-trigger')),
      );
      await tester.tap(keyboardTrigger);
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNWidgets(2));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'l2');
    });

    for (final size in [
      const Size(360, 800),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          'dropdown terbuka tidak terpotong layar ${size.width.toInt()}x${size.height.toInt()} × $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Align(
                      alignment: Alignment.center,
                      child: AnchoredSelect<String>(
                        label: 'Pilih cabang operasional utama',
                        value: '0',
                        options: [
                          for (var i = 0; i < 12; i++)
                            AnchoredSelectOption(
                              value: '$i',
                              label:
                                  'Cabang Panjang Nomor $i Jakarta Selatan Barat',
                              subtitle: 'Jl. Raya Kemang Selatan No. $i',
                            ),
                        ],
                        onChanged: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(
              find.byKey(const ValueKey('anchored-select-trigger')),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final menuRect = tester.getRect(
              find
                  .ancestor(
                    of: find.byType(MenuItemButton).first,
                    matching: find.byType(Material),
                  )
                  .first,
            );
            expect(menuRect.left, greaterThanOrEqualTo(0));
            expect(menuRect.top, greaterThanOrEqualTo(0));
            expect(menuRect.right, lessThanOrEqualTo(size.width));
            expect(menuRect.bottom, lessThanOrEqualTo(size.height));
          },
        );
      }
    }
  });

  group('Integrasi layar memakai AnchoredSelect', () {
    testWidgets(
      'DevicePairingCodesSection memilih cabang lewat dropdown dan tombol memakai pilihan tanpa dialog pilih cabang',
      (tester) async {
        final service = _RecordingDeviceService();
        final branchA = Branch(
          id: 'b-1',
          organizationId: 'org-1',
          organizationName: 'Kopi Nusantara',
          name: 'Outlet Kemang',
          inventoryEnabled: true,
          isCurrent: true,
          isActive: true,
          role: 'owner',
          canManage: true,
        );
        final branchB = Branch(
          id: 'b-2',
          organizationId: 'org-1',
          organizationName: 'Kopi Nusantara',
          name: 'Outlet Senopati',
          inventoryEnabled: true,
          isCurrent: false,
          isActive: true,
          role: 'owner',
          canManage: true,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
               ...mainNavigationOverrides(
                 role: 'owner',
                 branches: [branchA, branchB],
               ),
               currentUserIdProvider.overrideWithValue('pemilik-uji'),
               deviceServiceProvider.overrideWithValue(service),
              pairingCodesProvider.overrideWith(
                (_, _) async => const <PairingCode>[],
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: DevicePairingCodesSection()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnchoredSelect<String>), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Outlet Senopati').last);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Buat kode pasang'));
        await tester.pumpAndSettle();

        // Tidak ada dialog tengah Pilih cabang; langsung ke dialog kata sandi untuk Outlet Senopati.
        expect(find.text('Pilih cabang'), findsNothing);
        expect(find.text('Cabang: Outlet Senopati'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'rahasia');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Buat kode'));
        await tester.pumpAndSettle();

        expect(service.lastCreatedBranchId, 'b-2');
      },
    );

    testWidgets(
      'DevicePairingCodesSection satu cabang menampilkan teks tanpa dropdown',
      (tester) async {
        const onlyBranch = Branch(
          id: 'b-1',
          organizationId: 'org-1',
          organizationName: 'Kopi Nusantara',
          name: 'Outlet Tunggal',
          inventoryEnabled: true,
          isCurrent: true,
          isActive: true,
          role: 'owner',
          canManage: true,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...mainNavigationOverrides(role: 'owner', branches: [onlyBranch]),
              pairingCodesProvider.overrideWith(
                (_, _) async => const <PairingCode>[],
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: DevicePairingCodesSection()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnchoredSelect<String>), findsNothing);
        expect(find.text('Cabang: Outlet Tunggal'), findsOneWidget);
      },
    );

    testWidgets(
      'ThisDeviceSettingsScreen memakai AnchoredSelect untuk laci perangkat ini',
      (tester) async {
        final regNotifier = _MutableSelectedRegisterNotifier();
        final registers = [
          const Register(
            id: 'r-1',
            storeId: 'outlet',
            code: 'REG-1',
            name: 'Kasir Depan',
            isActive: true,
          ),
          const Register(
            id: 'r-2',
            storeId: 'outlet',
            code: 'REG-2',
            name: 'Kasir Express',
            isActive: true,
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...mainNavigationOverrides(role: 'manager', fakeRegister: false),
              authorizedRegistersProvider.overrideWith((_) async => registers),
              selectedRegisterProvider.overrideWith(() => regNotifier),
            ],
            child: const MaterialApp(home: ThisDeviceSettingsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnchoredSelect<String?>), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
        await tester.pumpAndSettle();

        expect(find.text('Pilih laci perangkat ini'), findsNothing);
        await tester.tap(find.text('Kasir Express').last);
        await tester.pumpAndSettle();

        expect(regNotifier.current?.id, 'r-2');
        expect(find.text('Laci perangkat ini: Kasir Express.'), findsOneWidget);
      },
    );
  });
}
