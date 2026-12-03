import 'dart:io';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/products/manage_product_categories_screen.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _Categories extends ProductCategoriesNotifier {
  _Categories(this.rows, {this.error});

  final List<ProductCategory> rows;
  Object? error;

  @override
  Future<List<ProductCategory>> build() async {
    if (error != null) throw error!;
    return rows;
  }
}

Future<void> _mount(
  WidgetTester tester, {
  required List<ProductCategory> categories,
  required List<ProductCategoryUsage> usage,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  Object? categoryError,
  Object? usageError,
  bool offline = false,
}) async {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      currentUserIdProvider.overrideWithValue('owner-uji'),
      deviceTokenProvider.overrideWith((_) async => null),
      currentRoleProvider.overrideWithValue(StoreRole.owner),
      activeBranchNameProvider.overrideWithValue('Outlet Kemang'),
      isOfflineProvider.overrideWithValue(offline),
      productCategoriesProvider.overrideWith(
        () => _Categories(categories, error: categoryError),
      ),
      productCategoryUsageProvider.overrideWith((ref) async {
        if (usageError != null) throw usageError;
        return usage;
      }),
    ],
  );
  addTearDown(container.dispose);
  if (workspace == OwnerWorkspace.outlet) {
    container.read(workspaceProvider.notifier).enterOutlet();
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ManageProductCategoriesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const categories = [
    ProductCategory(id: 'cat-1', name: 'Minuman', isActive: true),
    ProductCategory(id: 'cat-2', name: 'Camilan', isActive: false),
  ];
  const usage = [
    ProductCategoryUsage(
      categoryId: 'cat-1',
      categoryName: 'Minuman',
      storeId: 'store-a',
      storeName: 'Outlet Kemang',
      activeProductCount: 4,
      totalProductCount: 5,
    ),
    ProductCategoryUsage(
      categoryId: 'cat-3',
      categoryName: 'Minuman',
      storeId: 'store-b',
      storeName: 'Outlet Menteng',
      activeProductCount: 2,
      totalProductCount: 3,
    ),
    ProductCategoryUsage(
      categoryId: 'cat-2',
      categoryName: 'Camilan',
      categoryIsActive: false,
      storeId: 'store-a',
      storeName: 'Outlet Kemang',
      activeProductCount: 0,
      totalProductCount: 1,
    ),
    ProductCategoryUsage(
      categoryId: 'cat-4',
      categoryName: 'Camilan',
      storeId: 'store-b',
      storeName: 'Outlet Menteng',
      activeProductCount: 1,
      totalProductCount: 2,
    ),
  ];

  testWidgets(
    'F3-2 Pusat: menampilkan filter Semua outlet / per outlet, jumlah aktif/total, catatan, dan tanpa tombol mutasi',
    (tester) async {
      await _mount(tester, categories: categories, usage: usage);

      expect(
        find.text('Untuk mengubah kategori, masuk ke outlet.'),
        findsOneWidget,
      );
      expect(find.text('Tambah kategori'), findsNothing);
      expect(find.text('Ubah nama'), findsNothing);
      expect(find.text('Nonaktifkan'), findsNothing);
      expect(find.text('Aktifkan kembali'), findsNothing);

      expect(find.text('Minuman'), findsNWidgets(2));
      expect(find.text('Outlet Kemang'), findsOneWidget);
      expect(find.text('4 aktif · 6 total produk'), findsOneWidget);
      expect(find.text('Outlet Menteng'), findsOneWidget);
      expect(find.text('3 aktif · 5 total produk'), findsOneWidget);

      expect(find.byType(AnchoredSelect<String>), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Outlet Kemang'));
      await tester.pumpAndSettle();

      expect(find.text('4 aktif · 6 total produk'), findsOneWidget);
      expect(find.text('Minuman'), findsOneWidget);
      expect(find.text('3 aktif · 5 total produk'), findsNothing);
    },
  );

  testWidgets('F3-2 Pusat: keadaan kosong, galat + coba lagi, dan offline', (
    tester,
  ) async {
    await _mount(tester, categories: const [], usage: const []);
    expect(find.text('Belum ada kategori produk.'), findsOneWidget);
    expect(find.text('Tambah kategori'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(
      tester,
      categories: categories,
      usage: const [],
      usageError: const SocketException('offline'),
      offline: true,
    );
    expect(find.textContaining('Tidak ada koneksi'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets('ISO-1 Outlet: judul menampilkan outlet dan tombol kelola', (
    tester,
  ) async {
    await _mount(
      tester,
      categories: categories,
      usage: usage,
      workspace: OwnerWorkspace.outlet,
    );
    expect(find.text('Kategori Produk · Outlet Kemang'), findsOneWidget);
    expect(find.text('Tambah kategori'), findsOneWidget);
    expect(find.text('Ubah nama'), findsNWidgets(2));
  });
}
