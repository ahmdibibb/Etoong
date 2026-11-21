import 'package:etoong/models/product.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Products extends ProductsNotifier {
  _Products(this.rows);
  final List<Product> rows;

  @override
  Future<List<Product>> build() async => rows;

  void publishCatalog(List<Product> products) => state = AsyncData(products);
}

Product product(String id, {bool active = true}) => Product(
  id: id,
  name: 'Kopi $id',
  category: 'Minuman',
  price: 8000,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  isActive: active,
);

void main() {
  test('nonaktif tidak ikut hasil POS atau pencarian', () async {
    final container = ProviderContainer(
      overrides: [
        productsProvider.overrideWith(
          () => _Products([product('aktif'), product('lama', active: false)]),
        ),
        currentUserProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    await container.read(productsProvider.future);
    expect(
      container.read(filteredProductsProvider).requireValue.map((p) => p.id),
      ['aktif'],
    );
    container.read(posSearchQueryProvider.notifier).update('Kopi lama');
    expect(container.read(filteredProductsProvider).requireValue, isEmpty);
  });

  test(
    'keranjang hanya menandai status diketahui atau DETAIL penolakan',
    () async {
      const rejected = '96e9837a-847a-47a5-afc4-9ce510a8c534';
      final container = ProviderContainer(
        overrides: [
          productsProvider.overrideWith(
            () =>
                _Products([product('lama', active: false), product(rejected)]),
          ),
          currentUserProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);
      await container.read(productsProvider.future);
      final cart = container.read(cartProvider.notifier)
        ..addItem(product('lama'))
        ..addItem(product('tidak-dimuat'))
        ..addItem(product(rejected));
      expect(container.read(blockedCartProductIdsProvider), {'lama'});

      const error = PostgrestException(
        code: '23514',
        message: 'Produk ini nonaktif. Keluarkan dari keranjang.',
        details: 'PK08_PRODUCT_INACTIVE:$rejected',
      );
      expect(cart.markCheckoutRejection(error), isTrue);
      expect(container.read(blockedCartProductIdsProvider), {'lama', rejected});
      expect(container.read(cartProvider).length, 3);
      cart.removeItem(product(rejected));
      expect(container.read(blockedCartProductIdsProvider), {'lama'});
      expect(container.read(filteredProductsProvider).requireValue, isEmpty);

      final notifier = container.read(productsProvider.notifier) as _Products;
      notifier.publishCatalog([
        product('lama', active: false),
        product(rejected),
      ]);
      expect(
        container.read(filteredProductsProvider).requireValue.map((p) => p.id),
        [rejected],
      );
    },
  );

  test(
    'filter POS menyatukan cermin teks berbeda dari ID kategori yang sama',
    () async {
      final first = product(
        'satu',
      ).copyWith(category: 'Minuman Baru', categoryId: 'minuman');
      final second = product(
        'dua',
      ).copyWith(category: 'Minuman Lama', categoryId: 'minuman');
      final legacy = product('tiga').copyWith(category: 'Minuman Baru');
      final container = ProviderContainer(
        overrides: [
          productsProvider.overrideWith(
            () => _Products([first, second, legacy]),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(productsProvider.future);
      container.read(posCategoryProvider.notifier).select('id:minuman');
      expect(
        container.read(filteredProductsProvider).requireValue.map((p) => p.id),
        ['satu', 'dua'],
      );
    },
  );
}
