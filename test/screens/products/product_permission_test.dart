import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/products/product_form_screen.dart';
import 'package:etoong/screens/products/product_list_screen.dart';
import 'package:etoong/screens/products/product_update_payload.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

class _ProductsNotifier extends ProductsNotifier {
  _ProductsNotifier(this.products);

  final List<Product> products;

  @override
  Future<List<Product>> build() async => products;
}

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(inventoryEnabled: true);
}

final _existingProduct = Product(
  id: 'product-1',
  name: 'Kopi Susu',
  category: 'Minuman',
  price: 15000,
  currentStock: 8,
  trackStock: true,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 2),
);

class _UsedProductNotifier extends _ProductsNotifier {
  _UsedProductNotifier() : super([_existingProduct]);

  @override
  Future<void> deleteProduct(String id) async {
    throw const PostgrestException(
      code: '23514',
      message: 'Produk ini sudah pernah dipakai. Pilih Nonaktifkan.',
      details: 'PK08_PRODUCT_IN_USE',
    );
  }

  @override
  Future<String?> updateProduct(String id, Map<String, dynamic> data) async {
    state = AsyncData([
      _existingProduct.copyWith(isActive: data['is_active'] as bool),
    ]);
    return null;
  }
}

List<Override> _overrides({
  required String role,
  ProductsNotifier Function()? products,
}) => [
  currentUserProvider.overrideWithValue(null),
  settingsProvider.overrideWith(_SettingsNotifier.new),
  storeAccessProvider.overrideWith(() => _AccessNotifier(role)),
  productsProvider.overrideWith(
    products ?? () => _ProductsNotifier([_existingProduct]),
  ),
];

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required String role,
  ProductsNotifier Function()? products,
}) async {
  final container = ProviderContainer(
    overrides: _overrides(role: role, products: products),
  );
  addTearDown(container.dispose);
  await container.read(productsProvider.future);
  await container.read(storeAccessProvider.future);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

EditableText _priceField(WidgetTester tester) {
  return tester
      .widgetList<EditableText>(find.byType(EditableText))
      .firstWhere(
        (field) => field.controller.text == _existingProduct.price.toString(),
      );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('cashier catalog has no add-product control', (tester) async {
    await _pump(
      tester,
      const ProductListScreen(),
      role: StoreRole.cashier,
      products: () => _ProductsNotifier(const []),
    );

    expect(find.text('Tambah Produk'), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
  });

  testWidgets('warehouse catalog can open the add-product form', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProductListScreen(),
      role: StoreRole.warehouse,
      products: () => _ProductsNotifier(const []),
    );

    expect(find.text('Tambah Produk'), findsOneWidget);
  });

  testWidgets('warehouse existing price is read-only with an explanation', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProductFormScreen(productId: 'product-1'),
      role: StoreRole.warehouse,
    );

    expect(_priceField(tester).readOnly, isTrue);
    expect(
      find.textContaining('Perubahan harga jual memerlukan izin khusus'),
      findsOneWidget,
    );
  });

  testWidgets('warehouse cannot see the delete control', (tester) async {
    await _pump(
      tester,
      const ProductFormScreen(productId: 'product-1'),
      role: StoreRole.warehouse,
    );

    expect(find.text('Hapus permanen'), findsNothing);
    expect(find.text('Produk aktif (tampil di kasir)'), findsNothing);
  });

  testWidgets('owner existing price stays editable and delete stays visible', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProductFormScreen(productId: 'product-1'),
      role: StoreRole.owner,
    );

    expect(_priceField(tester).readOnly, isFalse);
    expect(find.text('Hapus permanen'), findsOneWidget);
  });

  testWidgets('new product price remains editable for warehouse', (
    tester,
  ) async {
    await _pump(tester, const ProductFormScreen(), role: StoreRole.warehouse);

    final fields = tester.widgetList<EditableText>(find.byType(EditableText));
    expect(fields.any((field) => field.readOnly), isFalse);
  });

  testWidgets('izin gagal dibaca mengunci aksi kelola produk', (tester) async {
    final container = ProviderContainer(
      overrides: _overrides(role: StoreRole.owner),
    );
    addTearDown(container.dispose);
    await container.read(productsProvider.future);
    await container.read(storeAccessProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ProductFormScreen(productId: 'product-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hapus permanen'), findsOneWidget);
    expect(_priceField(tester).readOnly, isFalse);

    // Izin gagal dibaca saat refresh: nilai lama masih ada, tetapi aksi kelola
    // harus terkunci karena server tidak dapat dipastikan mengizinkannya.
    container.read(storeAccessProvider.notifier).state = AsyncValue.error(
      Exception('permission unavailable'),
      StackTrace.empty,
    );
    await tester.pumpAndSettle();

    expect(container.read(storeAccessProvider).hasValue, isTrue);
    expect(find.text('Hapus permanen'), findsNothing);
    expect(_priceField(tester).readOnly, isTrue);
  });

  testWidgets('daftar awal hanya aktif, filter Nonaktif membuka produk lama', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProductListScreen(),
      role: StoreRole.owner,
      products: () => _ProductsNotifier([
        _existingProduct,
        _existingProduct.copyWith(
          id: 'lama',
          name: 'Kopi Lama',
          isActive: false,
        ),
      ]),
    );
    expect(find.text('Kopi Susu'), findsOneWidget);
    expect(find.text('Kopi Lama'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Nonaktif'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi Lama'), findsOneWidget);
    expect(find.text('Kopi Susu'), findsNothing);
  });

  testWidgets(
    'hapus produk terpakai menawarkan nonaktif tanpa meninggalkan form',
    (tester) async {
      await _pump(
        tester,
        const ProductFormScreen(productId: 'product-1'),
        role: StoreRole.owner,
        products: _UsedProductNotifier.new,
      );
      await tester.tap(find.text('Hapus permanen'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Kopi Susu?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus permanen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Produk ini sudah pernah dipakai. Pilih Nonaktifkan.'),
        findsOneWidget,
      );
      expect(find.textContaining('PK08_PRODUCT_IN_USE'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductFormScreen), findsOneWidget);
      expect(find.text('Aktifkan kembali'), findsOneWidget);
      expect(find.text('Produk dinonaktifkan.'), findsOneWidget);
      await tester.ensureVisible(find.text('Aktifkan kembali'));
      await tester.tap(find.text('Aktifkan kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Produk aktif (tampil di kasir)'), findsOneWidget);
    },
  );

  group('update payload diff', () {
    test('memilih ID kategori semula tidak mengirim teks yang bisa usang', () {
      final payload = buildProductUpdatePayload(
        _existingProduct.copyWith(categoryId: 'minuman'),
        {'category_id': 'minuman', 'category': 'Minuman Baru', 'name': 'Kopi'},
      );
      expect(payload, {'name': 'Kopi'});
    });

    test('unchanged price is omitted from an update', () {
      final payload = buildProductUpdatePayload(_existingProduct, {
        'name': 'Kopi Susu',
        'category': 'Minuman',
        'price': 15000,
        'created_by': 'user-a',
      });

      expect(payload, isEmpty);
    });

    test('changed name is sent without an unchanged price', () {
      final payload = buildProductUpdatePayload(_existingProduct, {
        'name': 'Kopi Susu Gula Aren',
        'category': 'Minuman',
        'price': 15000,
        'created_by': 'user-a',
      });

      expect(payload, {'name': 'Kopi Susu Gula Aren'});
    });

    test('changed price is sent when the caller may edit it', () {
      final payload = buildProductUpdatePayload(_existingProduct, {
        'name': 'Kopi Susu',
        'category': 'Minuman',
        'price': 18000,
      });

      expect(payload, {'price': 18000});
    });
  });
}
