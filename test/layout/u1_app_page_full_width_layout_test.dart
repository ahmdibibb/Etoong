import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/branches/screens/branch_management_screen.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/inventory/screens/stock_movement_screen.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/purchasing/screens/purchase_list_screen.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/features/registers/screens/register_management_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_list_screen.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/all_transactions_screen.dart';
import 'package:etoong/screens/products/manage_product_categories_screen.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/features/activity_log/screens/activity_log_screen.dart';
import 'package:etoong/widgets/app_page.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

class _OverviewRepo extends BusinessOverviewRepository {
  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async =>
      BusinessOverview(
        generatedAt: DateTime.utc(2026, 12, 3, 8, 0),
        days: days,
        totals: const BusinessOverviewTotals(
          netSalesToday: 1200000,
          transactionCountToday: 15,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 5400000,
          openShiftCount: 1,
          staleOpenShiftCount: 0,
          lowStockCount: 0,
        ),
        stores: const [],
      );
}

class _ActivityRepo extends ActivityLogRepository {
  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async => const [];
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

class _PurchasesNotifier extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => const [];
}

class _OpnamesNotifier extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => const [];
}

class _RegistersNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [
    Register(
      id: 'reg-1',
      storeId: 'outlet',
      code: 'R1',
      name: 'Kasir 1',
      isActive: true,
    ),
  ];
}

class _SelectedRegisterNotifier extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => null;
}

class _LastOutletSettings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: 'outlet', isLoaded: true);
}

List<Override> _overrides({bool fakeSettings = true}) => [
  ...mainNavigationOverrides(
    role: StoreRole.owner,
    branches: navigationBranches(canManage: true),
    hasProducts: true,
    fakeSettings: fakeSettings,
  ),
  appAccessProvider.overrideWith((_) => AppAccessState.ready),
  businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
  activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
  teamListProvider.overrideWith(_TeamNotifier.new),
  purchaseInvoicesProvider.overrideWith(_PurchasesNotifier.new),
  stockOpnameSessionsProvider.overrideWith(_OpnamesNotifier.new),
  stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
  registerManagementProvider.overrideWith(_RegistersNotifier.new),
  registeredDevicesProvider.overrideWith(
    (_) async => const <RegisteredDevice>[],
  ),
  pairingCodesProvider.overrideWith((_, _) async => const <PairingCode>[]),
  selectedRegisterProvider.overrideWith(_SelectedRegisterNotifier.new),
];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final size in [
    const Size(360, 800),
    const Size(393, 851),
    const Size(1024, 720),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('UI-5 Hak Akses $size skala $scale', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            retry: (_, _) => null,
            overrides: _overrides(),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const Scaffold(body: ManageAccessScreen(embedded: true)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppPage), findsOneWidget);
        expect(find.byTooltip('Muat ulang'), findsOneWidget);
        expect(find.text('Tambah Anggota'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
      for (final count in [1, 2]) {
        testWidgets('UI-5 header $size skala $scale, $count aksi', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.reset);
          final presses = <int>[];
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: AppPage(
                title: 'Perangkat & kode pasang',
                leading: const BackButton(),
                actions: [
                  for (var i = 0; i < count; i++)
                    FilledButton(
                      key: ValueKey('aksi-$i'),
                      onPressed: () => presses.add(i),
                      child: Text(i == 0 ? 'Tambah' : 'Muat ulang'),
                    ),
                ],
                child: const Text('Isi'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final heading = find.text('Perangkat & kode pasang');
          final headingRect = tester.getRect(heading);
          expect(tester.widget<Text>(heading).maxLines, 2);
          expect(tester.widget<Text>(heading).overflow, TextOverflow.ellipsis);
          for (var i = 0; i < count; i++) {
            final action = find.byKey(ValueKey('aksi-$i'));
            final rect = tester.getRect(action);
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
            if (size.width < 600) {
              // Keputusan D4: lebar intrinsik (bukan selebar layar); bila skala >= 1.5
              // atau tidak muat di samping judul, pindah ke baris bawah rata kanan.
              expect(rect.width, lessThan(size.width - 32));
              if (scale >= 1.5) {
                expect(rect.top, greaterThanOrEqualTo(headingRect.bottom));
              } else {
                expect(
                  rect.left >= headingRect.right ||
                      rect.top >= headingRect.bottom,
                  isTrue,
                );
              }
            } else {
              expect(rect.left, greaterThanOrEqualTo(headingRect.right));
            }
            await tester.tap(action);
          }
          if (size.width < 600 && count == 2) {
            final first = tester.getRect(find.byKey(const ValueKey('aksi-0')));
            final second = tester.getRect(find.byKey(const ValueKey('aksi-1')));
            expect(second.right, closeTo(size.width - 16, 1.0));
            expect(
              second.top >= first.bottom
                  ? second.top - first.bottom
                  : second.left - first.right,
              8,
            );
          }
          expect(presses, List.generate(count, (i) => i));
          expect(tester.takeException(), isNull);
        });
      }
      testWidgets('UI-5 rute perangkat Pusat $size skala $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final container = ProviderContainer.test(
          overrides: [
            ..._overrides(fakeSettings: false),
            settingsProvider.overrideWith(_LastOutletSettings.new),
          ],
        );
        final router = container.read(routerProvider);
        addTearDown(router.dispose);
        router.go('/settings/perangkat');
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
        expect(
          container.read(effectiveWorkspaceProvider),
          OwnerWorkspace.pusat,
        );
        final field = tester.widget<AnchoredSelect<String>>(
          find.byType(AnchoredSelect<String>),
        );
        expect(field.options.length, greaterThan(1));
        expect(field.value, isNull);
        expect(find.text('Pilih outlet'), findsOneWidget);
        final create = find.widgetWithText(FilledButton, 'Buat kode pasang');
        expect(tester.widget<FilledButton>(create).onPressed, isNull);
        if (size.width < 600) {
          final title = find.text('Perangkat & kode pasang');
          final action = find.byKey(const Key('make-cashier-device-cta'));
          expect(
            tester.getTopLeft(action).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(title).dy),
          );
          expect(
            tester.getSize(action).width,
            scale == 1.0
                ? lessThan(size.width - 32)
                : lessThanOrEqualTo(size.width - 32),
          );
          expect(tester.getTopRight(action).dx, closeTo(size.width - 16, 1.0));
          expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
          final trigger = find.byKey(const ValueKey('anchored-select-trigger'));
          await tester.ensureVisible(trigger);
          await tester.pumpAndSettle();
          await tester.tap(trigger);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(MenuItemButton).last);
          await tester.pumpAndSettle();
          expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('UI-5 rute perangkat Outlet memakai outlet yang sedang dibuka', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final container = ProviderContainer.test(
      overrides: [
        ..._overrides(fakeSettings: false),
        settingsProvider.overrideWith(_LastOutletSettings.new),
      ],
    );
    final router = container.read(routerProvider);
    addTearDown(router.dispose);
    container.read(workspaceProvider.notifier).enterOutlet();
    router.go('/settings/perangkat');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.lightTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(effectiveWorkspaceProvider), OwnerWorkspace.outlet);
    expect(
      tester
          .widget<AnchoredSelect<String>>(find.byType(AnchoredSelect<String>))
          .value,
      'outlet',
    );
    final create = find.widgetWithText(FilledButton, 'Buat kode pasang');
    expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  group('AppPage ukuran dan padding', () {
    testWidgets(
      'tablet 1280x800 mengisi lebar penuh dengan padding 24 dan atas 20 tanpa hamburger',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const markerKey = ValueKey('app-page-marker');
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AppPage(
                title: 'Ringkasan Usaha',
                subtitle: 'Ringkasan seluruh cabang',
                actions: [
                  IconButton(
                    tooltip: 'Muat ulang',
                    onPressed: () {},
                    icon: const Icon(Icons.refresh),
                  ),
                ],
                child: Container(
                  key: markerKey,
                  height: 40,
                  color: AppColors.surface,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Buka menu'), findsNothing);
        final rect = tester.getRect(find.byKey(markerKey));
        expect(rect.left, 24);
        expect(1280 - rect.right, 24);
        expect(rect.width, 1280 - 48);

        final titleRect = tester.getRect(find.text('Ringkasan Usaha'));
        expect(titleRect.top, 20);
        expect(titleRect.left, 24);
      },
    );

    testWidgets(
      'tablet ultrawide (> 1680 + 72) membatasi lebar 1680 dan memusatkan isi',
      (tester) async {
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const markerKey = ValueKey('app-page-ultrawide');
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AppPage(
                title: 'Laporan',
                scrollable: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    key: markerKey,
                    width: double.infinity,
                    height: 40,
                    color: AppColors.surface,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rect = tester.getRect(find.byKey(markerKey));
        // Kontainer AppPage lebar maks 1680 dipusatkan -> margin kiri/kanan luar (1920 - 1680)/2 = 120,
        // ditambah padding dalam 24 = 144 dari masing-masing tepi layar.
        expect(rect.left, 144);
        expect(1920 - rect.right, 144);
        expect(rect.width, 1680 - 48);
      },
    );

    testWidgets(
      'HP 360x800 mengisi lebar penuh dengan padding 16 dan atas 12',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const markerKey = ValueKey('app-page-phone');
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AppPage(
                title: 'Cabang',
                subtitle: 'Daftar outlet',
                child: Container(
                  key: markerKey,
                  height: 40,
                  color: AppColors.surface,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Buka menu'), findsOneWidget);
        final rect = tester.getRect(find.byKey(markerKey));
        expect(rect.left, 16);
        expect(360 - rect.right, 16);
        expect(rect.width, 360 - 32);
      },
    );

    for (final size in [
      const Size(360, 800),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          'AppPage tanpa overflow dengan teks panjang ${size.width.toInt()}x${size.height.toInt()} × $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              ProviderScope(
                overrides: _overrides(),
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: AppPage(
                    title: 'Judul Halaman Sangat Panjang Untuk Uji Responsif',
                    subtitle:
                        'Subjudul penjelasan lengkap untuk berbagai peran dan cabang aktif',
                    actions: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () {},
                        icon: const Icon(Icons.add),
                        label: const Text('Tambah'),
                      ),
                    ],
                    child: const Text('Isi halaman'),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('AppResponsiveGrid', () {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('HP 360x800 skala $scale kolom turun ke 1 saat >= 1.5', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: AppResponsiveGrid(
                  minTileWidth: 150,
                  spacing: 12,
                  children: const [
                    SizedBox(key: ValueKey('tile-0'), height: 40),
                    SizedBox(key: ValueKey('tile-1'), height: 40),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final t0 = tester.getTopLeft(find.byKey(const ValueKey('tile-0')));
        final t1 = tester.getTopLeft(find.byKey(const ValueKey('tile-1')));
        if (scale >= 1.5) {
          expect(t1.dy, greaterThan(t0.dy));
        } else {
          expect(t1.dy, t0.dy);
        }
      });
    }

    testWidgets('tablet 1280x800 mengisi banyak kolom secara merata', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: AppResponsiveGrid(
                minTileWidth: 260,
                spacing: 12,
                children: [
                  for (var i = 0; i < 4; i++)
                    SizedBox(key: ValueKey('t-$i'), height: 40),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final ys = {
        for (var i = 0; i < 4; i++)
          tester.getTopLeft(find.byKey(ValueKey('t-$i'))).dy,
      };
      expect(ys.length, 1);
    });
  });

  group(
    'Layar tab utama pada tablet 1280x800 memakai lebar penuh tanpa pembatas sempit',
    () {
      final screenCases = <String, Widget>{
        'Ringkasan Usaha': const BusinessOverviewScreen(),
        'Laporan': const ReportScreen(),
        'Log Aktivitas': const ActivityLogScreen(),
        'Pengaturan': const SettingsScreen(),
        'Kategori Produk': const ManageProductCategoriesScreen(),
        'Cabang': const BranchManagementScreen(),
        'Karyawan': const TeamScreen(),
        'Perangkat & kode pasang': const DeviceSettingsScreen(),
        'Perangkat ini': const ThisDeviceSettingsScreen(),
        'Riwayat Transaksi': const AllTransactionsScreen(),
        'Register kasir': const RegisterManagementScreen(),
      };

      for (final entry in screenCases.entries) {
        testWidgets('${entry.key} memakai AppPage di 1280x800 tanpa overflow', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(1280, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: _overrides(),
              child: MaterialApp(theme: AppTheme.lightTheme, home: entry.value),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final appPageFinder = find.byType(AppPage);
          expect(appPageFinder, findsOneWidget);
          final pageSize = tester.getSize(appPageFinder);
          expect(pageSize.width, 1280);

          // Pastikan tidak ada pembatas lebar sempit (< 1280) yang menyisakan margin kosong.
          final constrainedBoxes = tester.widgetList<ConstrainedBox>(
            find.descendant(
              of: appPageFinder,
              matching: find.byType(ConstrainedBox),
            ),
          );
          for (final box in constrainedBoxes) {
            final maxW = box.constraints.maxWidth;
            if (maxW.isFinite && maxW >= 700) {
              expect(
                maxW,
                greaterThanOrEqualTo(1280),
                reason:
                    '${entry.key} masih punya ConstrainedBox sempit (maxWidth: $maxW)',
              );
            }
          }
        });
      }

      testWidgets(
        'MainShell + 1280x800 tidak menyisakan margin kosong > 24 dp di samping padding',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final container = ProviderContainer.test(overrides: _overrides());
          addTearDown(container.dispose);
          final router = container.read(routerProvider);
          addTearDown(router.dispose);
          router.go('/business');

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: router,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final appPageRect = tester.getRect(find.byType(AppPage));
          // Menu samping sempit = 72 dp + VerticalDivider 1 dp, isi mengisi penuh sisa 1207 dp.
          expect(appPageRect.left, 73);
          expect(appPageRect.right, 1280);
          expect(appPageRect.width, 1207);

          final headingRect = tester.getRect(find.text('Ringkasan Usaha'));
          expect(headingRect.left - appPageRect.left, 24);
        },
      );

      final operationalCases = <String, Widget>{
        'Pembelian': const PurchaseListScreen(),
        'Stok Opname': const StockOpnameListScreen(),
        'Mutasi Stok': const StockMovementScreen(),
        'Hak Akses': const ManageAccessScreen(),
      };

      for (final entry in operationalCases.entries) {
        testWidgets('${entry.key} di 1280x800 tanpa pembatas sempit 900/960', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(1280, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: _overrides(),
              child: MaterialApp(theme: AppTheme.lightTheme, home: entry.value),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final constrainedBoxes = tester.widgetList<ConstrainedBox>(
            find.byType(ConstrainedBox),
          );
          for (final box in constrainedBoxes) {
            final maxW = box.constraints.maxWidth;
            if (maxW.isFinite && maxW >= 700 && maxW < 1680) {
              fail('${entry.key} masih punya pembatas maxWidth $maxW');
            }
          }
        });
      }
    },
  );
}
