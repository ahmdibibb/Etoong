import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';

Product _product({
  String id = 'p-1',
  int currentStock = 3,
  bool trackStock = true,
}) => Product(
  id: id,
  name: 'Kopi Susu',
  category: 'Minuman',
  price: 18000,
  currentStock: currentStock,
  trackStock: trackStock,
  createdAt: DateTime.parse('2026-10-25T10:00:00Z'),
  updatedAt: DateTime.parse('2026-10-25T10:00:00Z'),
);

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [currentUserIdProvider.overrideWithValue('u-test')],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('CartNotifier — batas sisa stok', () {
    test('addItem tanpa checkStock tidak dibatasi', () {
      final container = _container();
      final cart = container.read(cartProvider.notifier);
      final product = _product(currentStock: 1);

      expect(cart.addItem(product), isTrue);
      expect(cart.addItem(product), isTrue);
      expect(container.read(cartProvider).single.quantity, equals(2));
    });

    test('addItem menolak item ketika kuantitas mencapai availableStock', () {
      final container = _container();
      final cart = container.read(cartProvider.notifier);
      final product = _product(currentStock: 2);

      expect(
        cart.addItem(product, checkStock: true, availableStock: 2),
        isTrue,
      );
      expect(
        cart.addItem(product, checkStock: true, availableStock: 2),
        isTrue,
      );
      // Unit ke-3 akan melebihi stok fisik → ditolak, state tidak berubah.
      expect(
        cart.addItem(product, checkStock: true, availableStock: 2),
        isFalse,
      );
      expect(container.read(cartProvider).single.quantity, equals(2));
    });

    test('stok 0 menolak penambahan pertama', () {
      final container = _container();
      final cart = container.read(cartProvider.notifier);

      expect(
        cart.addItem(_product(currentStock: 0), checkStock: true, availableStock: 0),
        isFalse,
      );
      expect(container.read(cartProvider), isEmpty);
    });

    test('batas dihitung per produk', () {
      final container = _container();
      final cart = container.read(cartProvider.notifier);
      final a = _product(id: 'p-a', currentStock: 1);
      final b = _product(id: 'p-b', currentStock: 5);

      expect(cart.addItem(a, checkStock: true, availableStock: 1), isTrue);
      expect(cart.addItem(a, checkStock: true, availableStock: 1), isFalse);
      expect(cart.addItem(b, checkStock: true, availableStock: 5), isTrue);
      expect(container.read(cartProvider).length, equals(2));
    });

    test('removeItem membebaskan kembali slot stok', () {
      final container = _container();
      final cart = container.read(cartProvider.notifier);
      final product = _product(currentStock: 1);

      expect(cart.addItem(product, checkStock: true, availableStock: 1), isTrue);
      expect(cart.addItem(product, checkStock: true, availableStock: 1), isFalse);

      cart.removeItem(product);
      expect(cart.addItem(product, checkStock: true, availableStock: 1), isTrue);
      expect(container.read(cartProvider).single.quantity, equals(1));
    });
  });
}
