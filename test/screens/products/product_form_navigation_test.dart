import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:etoong/screens/products/product_form_screen.dart';

class _SuccessfulProductsNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const [];

  @override
  Future<String?> createProduct(Map<String, dynamic> data) async => null;
}

class _TestSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial();
}

class _OwnerAccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: StoreRole.owner,
    permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'empty dashboard pushes product form so back navigation remains available',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/products/create',
            builder: (_, _) => const Scaffold(body: Text('Form Produk')),
          ),
        ],
      );
      addTearDown(router.dispose);

      final container = ProviderContainer(
        overrides: [
          productsProvider.overrideWith(_SuccessfulProductsNotifier.new),
          storeAccessProvider.overrideWith(_OwnerAccessNotifier.new),
        ],
      );
      addTearDown(container.dispose);
      await container.read(productsProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah produk'));
      await tester.pumpAndSettle();

      expect(find.text('Form Produk'), findsOneWidget);
      expect(router.canPop(), isTrue);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Tambahkan produk pertama'), findsOneWidget);
    },
  );

  testWidgets(
    'successful save opened as root route returns to product list without GoError',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/products/create',
        routes: [
          GoRoute(
            path: '/products',
            builder: (_, _) => const Scaffold(body: Text('Daftar Produk')),
          ),
          GoRoute(
            path: '/products/create',
            builder: (_, _) => const ProductFormScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          productsProvider.overrideWith(_SuccessfulProductsNotifier.new),
          settingsProvider.overrideWith(_TestSettingsNotifier.new),
          storeAccessProvider.overrideWith(_OwnerAccessNotifier.new),
        ],
      );
      addTearDown(container.dispose);
      await container.read(productsProvider.future);
      await container.read(storeAccessProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      final nameField = find.widgetWithText(TextFormField, 'Nama produk');
      final priceField = find.widgetWithText(TextFormField, 'Harga jual');

      await tester.enterText(nameField, 'Kopi Tubruk');
      await tester.enterText(priceField, '12000');
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Daftar Produk'), findsOneWidget);
    },
  );
}
