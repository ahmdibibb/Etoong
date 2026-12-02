import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/products/product_form_screen.dart';
import 'package:etoong/screens/settings/tax_settings_screen.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:etoong/widgets/owner_outlet_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../support/contrast.dart';
import '../../support/main_navigation_fixtures.dart';

class _OverviewRepo extends BusinessOverviewRepository {
  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async =>
      BusinessOverview(
        generatedAt: DateTime.utc(2026, 12, 2, 8, 0),
        days: days,
        totals: const BusinessOverviewTotals(
          netSalesToday: 1200000,
          transactionCountToday: 15,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 5400000,
          openShiftCount: 2,
          staleOpenShiftCount: 0,
          lowStockCount: 0,
        ),
        stores: const [
          BusinessOverviewStore(
            storeId: 'outlet',
            name: 'Cabang Utama',
            netSalesToday: 800000,
            transactionCountToday: 10,
            voidedCountToday: 0,
            voidedAmountToday: 0,
            netSalesRange: 3400000,
            daily: [],
            openShiftCount: 1,
            staleOpenShiftCount: 0,
            lowStockCount: 0,
          ),
          BusinessOverviewStore(
            storeId: 'outlet-b',
            name: 'Cabang Barat',
            netSalesToday: 400000,
            transactionCountToday: 5,
            voidedCountToday: 0,
            voidedAmountToday: 0,
            netSalesRange: 2000000,
            daily: [],
            openShiftCount: 1,
            staleOpenShiftCount: 0,
            lowStockCount: 0,
          ),
        ],
      );
}

class _TrackingBranchesNotifier extends BranchesNotifier {
  final List<String> switchedTo = [];

  @override
  Future<List<Branch>> build() async => navigationBranches(name: 'Cabang Utama');

  @override
  Future<String?> switchBranch(String storeId) async {
    switchedTo.add(storeId);
    final current = state.asData?.value ?? const <Branch>[];
    state = AsyncData([
      for (final b in current) b.copyWith(isCurrent: b.id == storeId),
    ]);
    return null;
  }
}

class _FakeProductsNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => [
    Product(
      id: 'kopi',
      name: 'Kopi Susu',
      category: 'Minuman',
      price: 15000,
      currentStock: 8,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];

  @override
  Future<String?> updateProduct(String id, Map<String, dynamic> fields) async {
    return null;
  }
}

class _FakeCategoriesNotifier extends ProductCategoriesNotifier {
  @override
  Future<List<ProductCategory>> build() async => const [
    ProductCategory(
      id: 'cat-1',
      name: 'Minuman',
      isActive: true,
    ),
  ];
}

class _FakeSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeName: 'Cabang Utama', isLoaded: true);

  @override
  Future<bool> updateSettings(SettingsState newState) async {
    state = newState;
    return true;
  }
}

Future<(ProviderContainer, _TrackingBranchesNotifier)> _pumpRouter(
  WidgetTester tester, {
  String role = StoreRole.owner,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  String? deviceToken,
  String initialPath = '/business',
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final branchesNotifier = _TrackingBranchesNotifier();
  final container = ProviderContainer.test(
    overrides: [
      ...mainNavigationOverrides(
        role: role,
        loadToken: (_) => deviceToken,
        fakeBranches: false,
      ),
      currentUserIdProvider.overrideWithValue('user-uji'),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      branchesProvider.overrideWith(() => branchesNotifier),
      businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
    ],
  );
  addTearDown(container.dispose);

  if (role == StoreRole.owner) {
    if (workspace == OwnerWorkspace.outlet) {
      container.read(workspaceProvider.notifier).enterOutlet();
    } else {
      container.read(workspaceProvider.notifier).enterPusat();
    }
  }
  await container.read(appAccessProvider.future);
  await container.read(branchesProvider.future);
  final router = container.read(routerProvider);
  router.go(initialPath);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (container, branchesNotifier);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('F1-3a Masuk outlet memakai dialog konfirmasi', () {
    testWidgets(
      'Batal tidak mengganti cabang; Masuk outlet pindah cabang, tampil snackbar & pita',
      (tester) async {
        final (container, branches) = await _pumpRouter(tester);
        final router = container.read(routerProvider);

        final secondEnter = find.widgetWithText(FilledButton, 'Masuk outlet').last;
        await tester.scrollUntilVisible(
          secondEnter,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(secondEnter);
        await tester.pumpAndSettle();

        expect(find.text('Masuk ke outlet Cabang Barat?'), findsOneWidget);
        expect(
          find.text('Data dan transaksi yang Anda lihat berikutnya milik outlet ini.'),
          findsOneWidget,
        );

        // Batal tidak mengganti cabang maupun ruang kerja.
        await tester.tap(find.widgetWithText(TextButton, 'Batal'));
        await tester.pumpAndSettle();
        expect(branches.switchedTo, isEmpty);
        expect(container.read(workspaceProvider), OwnerWorkspace.pusat);
        expect(router.state.uri.path, '/business');

        // Masuk outlet berhasil memindahkan cabang dan menampilkan snackbar.
        await tester.tap(secondEnter);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(FilledButton, 'Masuk outlet'),
          ),
        );
        await tester.pumpAndSettle();

        expect(branches.switchedTo, ['outlet-b']);
        expect(container.read(workspaceProvider), OwnerWorkspace.outlet);
        expect(router.state.uri.path, '/dashboard');
        expect(
          find.text('Anda sekarang di outlet Cabang Barat.'),
          findsOneWidget,
        );
      },
    );
  });

  group('F1-3b Pita outlet tetap', () {
    testWidgets(
      'pita tampil untuk Pemilik di outlet, tidak ikut tergulir, tanpa duplikat header, kembali tanpa konfirmasi',
      (tester) async {
        final (container, _) = await _pumpRouter(
          tester,
          role: StoreRole.owner,
          workspace: OwnerWorkspace.outlet,
          initialPath: '/dashboard',
        );
        final router = container.read(routerProvider);

        expect(
          find.byKey(const ValueKey('owner-outlet-banner')),
          findsOneWidget,
        );
        expect(find.text('Anda di outlet Cabang Utama'), findsOneWidget);
        final backBtn = find.widgetWithText(
          FilledButton,
          'Kembali ke Ringkasan Usaha',
        );
        expect(backBtn, findsOneWidget);
        expect(tester.getSize(backBtn).height, greaterThanOrEqualTo(48));

        // Header tidak lagi memiliki tombol Ringkasan Usaha ganda.
        expect(
          find.descendant(
            of: find.byType(BranchEmployeeHeader),
            matching: find.widgetWithText(TextButton, 'Ringkasan Usaha'),
          ),
          findsNothing,
        );

        // Kontras WCAG AA untuk pita dan tombol.
        expect(
          contrastRatio(OwnerOutletBanner.textColor, OwnerOutletBanner.surfaceColor),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(
            OwnerOutletBanner.buttonForeground,
            OwnerOutletBanner.buttonBackground,
          ),
          greaterThanOrEqualTo(4.5),
        );

        // Pita tidak ikut tergulir saat halaman digulir.
        final beforeTop = tester.getTopLeft(find.byType(OwnerOutletBanner));
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.byType(OwnerOutletBanner)), beforeTop);

        // Kembali langsung tanpa konfirmasi dan muncul snackbar.
        await tester.tap(backBtn);
        await tester.pumpAndSettle();
        expect(container.read(workspaceProvider), OwnerWorkspace.pusat);
        expect(router.state.uri.path, '/business');
        expect(find.text('Kembali ke Ringkasan Usaha.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('owner-outlet-banner')),
          findsNothing,
        );
      },
    );

    for (final spec in [
      (label: 'Pemilik pusat', role: StoreRole.owner, ws: OwnerWorkspace.pusat, tok: null as String?, path: '/business'),
      (label: 'Manajer', role: StoreRole.manager, ws: OwnerWorkspace.outlet, tok: null as String?, path: '/dashboard'),
      (label: 'Kasir', role: StoreRole.cashier, ws: OwnerWorkspace.outlet, tok: 'tok-1' as String?, path: '/pos'),
      (label: 'Gudang', role: StoreRole.staff, ws: OwnerWorkspace.outlet, tok: null as String?, path: '/dashboard'),
    ]) {
      testWidgets('pita tidak tampil untuk ${spec.label}', (tester) async {
        await _pumpRouter(
          tester,
          role: spec.role,
          workspace: spec.ws,
          deviceToken: spec.tok,
          initialPath: spec.path,
        );
        expect(
          find.byKey(const ValueKey('owner-outlet-banner')),
          findsNothing,
        );
      });
    }
  });

  group('F1-3c Alert perubahan satu pintu', () {
    Future<void> pumpProductEdit(
      WidgetTester tester, {
      required String role,
      required OwnerWorkspace workspace,
      bool changePrice = false,
    }) async {
      final container = ProviderContainer.test(
        overrides: [
          ...mainNavigationOverrides(
            role: role,
            fakeProducts: false,
            fakeSettings: false,
            fakeBranches: false,
          ),
          productsProvider.overrideWith(_FakeProductsNotifier.new),
          productCategoriesProvider.overrideWith(_FakeCategoriesNotifier.new),
          settingsProvider.overrideWith(_FakeSettingsNotifier.new),
          branchesProvider.overrideWith(_TrackingBranchesNotifier.new),
        ],
      );
      addTearDown(container.dispose);
      if (role == StoreRole.owner) {
        if (workspace == OwnerWorkspace.outlet) {
          container.read(workspaceProvider.notifier).enterOutlet();
        } else {
          container.read(workspaceProvider.notifier).enterPusat();
        }
      }
      await container.read(productsProvider.future);
      await container.read(productCategoriesProvider.future);
      await container.read(branchesProvider.future);

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
          ),
          GoRoute(
            path: '/edit',
            builder: (_, _) => const ProductFormScreen(productId: 'kopi'),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      router.push('/edit');
      await tester.pumpAndSettle();

      if (changePrice) {
        final priceField = find.widgetWithText(TextFormField, 'Harga jual');
        await tester.ensureVisible(priceField);
        await tester.enterText(priceField, '18000');
      }
      final saveBtn = find.widgetWithText(ElevatedButton, 'Simpan perubahan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Pemilik di outlet melihat pesan perubahan produk',
      (tester) async {
        await pumpProductEdit(
          tester,
          role: StoreRole.owner,
          workspace: OwnerWorkspace.outlet,
        );
        expect(
          find.text('Anda baru saja mengubah produk di outlet Cabang Utama.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Pemilik di outlet melihat pesan perubahan harga produk',
      (tester) async {
        await pumpProductEdit(
          tester,
          role: StoreRole.owner,
          workspace: OwnerWorkspace.outlet,
          changePrice: true,
        );
        expect(
          find.text(
            'Anda baru saja mengubah harga produk di outlet Cabang Utama.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Manajer tetap memakai pesan bawaan saat mengubah produk',
      (tester) async {
        await pumpProductEdit(
          tester,
          role: StoreRole.manager,
          workspace: OwnerWorkspace.outlet,
        );
        expect(find.text('Produk berhasil diperbarui'), findsOneWidget);
        expect(find.textContaining('Anda baru saja mengubah'), findsNothing);
      },
    );

    testWidgets(
      'Pengaturan Pajak di outlet menampilkan alert perubahan hanya untuk Pemilik di outlet',
      (tester) async {
        final container = ProviderContainer.test(
          overrides: [
            ...mainNavigationOverrides(
              role: StoreRole.owner,
              fakeSettings: false,
              fakeBranches: false,
            ),
            settingsProvider.overrideWith(_FakeSettingsNotifier.new),
            branchesProvider.overrideWith(_TrackingBranchesNotifier.new),
          ],
        );
        addTearDown(container.dispose);
        container.read(workspaceProvider.notifier).enterOutlet();
        await container.read(branchesProvider.future);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: TaxSettingsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byType(Switch).first);
        await tester.pumpAndSettle();
        expect(
          find.text('Anda baru saja mengubah pajak di outlet Cabang Utama.'),
          findsOneWidget,
        );
      },
    );
  });
}
