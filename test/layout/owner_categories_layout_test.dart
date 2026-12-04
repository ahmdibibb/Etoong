import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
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
  @override
  Future<List<ProductCategory>> build() async => const [
    ProductCategory(
      id: 'cat-1',
      name: 'Minuman Dingin dan Kopi Spesialti Nusantara',
      isActive: true,
      productCount: 14,
    ),
    ProductCategory(
      id: 'cat-2',
      name: 'Makanan Ringan Kemasan',
      isActive: false,
      productCount: 3,
    ),
  ];
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const viewports = [
    Size(360, 800),
    Size(393, 851),
    Size(1024, 720),
    Size(1280, 800),
  ];

  for (final workspace in [OwnerWorkspace.pusat, OwnerWorkspace.outlet]) {
    for (final size in viewports) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets(
          'F3-2 Kategori ${workspace.name} ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final container = ProviderContainer(
              retry: (_, _) => null,
              overrides: [
                currentUserIdProvider.overrideWithValue('owner-uji'),
                deviceTokenProvider.overrideWith((_) async => null),
                currentRoleProvider.overrideWithValue(StoreRole.owner),
                activeBranchNameProvider.overrideWithValue(
                  'Outlet Kemang Raya Selatan',
                ),
                productCategoriesProvider.overrideWith(_Categories.new),
                productCategoryUsageProvider.overrideWith(
                  (_) async => const [
                    ProductCategoryUsage(
                      categoryId: 'cat-1',
                      categoryName:
                          'Minuman Dingin dan Kopi Spesialti Nusantara',
                      storeId: 'store-a',
                      storeName: 'Outlet Kemang Raya Selatan',
                      activeProductCount: 10,
                      totalProductCount: 14,
                    ),
                    ProductCategoryUsage(
                      categoryId: 'cat-3',
                      categoryName:
                          'Minuman Dingin dan Kopi Spesialti Nusantara',
                      storeId: 'store-b',
                      storeName: 'Outlet Menteng Jakarta Pusat',
                      activeProductCount: 4,
                      totalProductCount: 6,
                    ),
                  ],
                ),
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
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const ManageProductCategoriesScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            if (workspace == OwnerWorkspace.pusat) {
              expect(find.byType(AnchoredSelect<String>), findsOneWidget);
              _expectTarget(
                tester,
                find.byKey(const ValueKey('anchored-select-trigger')),
              );
              expect(
                find.text('Untuk mengubah kategori, masuk ke outlet.'),
                findsOneWidget,
              );
              expect(
                find.byKey(const ValueKey('category-outlet-store-a')),
                findsOneWidget,
              );
              expect(
                find.byKey(const ValueKey('category-matrix-horizontal-scroll')),
                findsNothing,
              );
            } else {
              _expectTarget(
                tester,
                find.widgetWithText(FilledButton, 'Tambah kategori'),
              );
              _expectTarget(
                tester,
                find.widgetWithText(TextButton, 'Ubah nama').first,
              );
              expect(
                find.text('Kategori Produk · Outlet Kemang Raya Selatan'),
                findsOneWidget,
              );
              if (size.shortestSide >= 600) {
                final firstTop = tester
                    .getTopLeft(
                      find.text('Minuman Dingin dan Kopi Spesialti Nusantara'),
                    )
                    .dy;
                final secondTop = tester
                    .getTopLeft(find.text('Makanan Ringan Kemasan'))
                    .dy;
                expect((firstTop - secondTop).abs(), lessThan(4));
              }
            }
          },
        );
      }
    }
  }
}
