import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:etoong/screens/pos/widgets/cart_item_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'cart_screen_fixture.dart';

Future<ProviderContainer> _pumpCart(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = await cartFixtureContainer();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: CartScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder _tileAction(String id, String tooltip) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is CartItemTile && widget.item.product.id == id,
  ),
  matching: find.byTooltip(tooltip),
);

void main() {
  testWidgets(
    'aksi item tetap mengenai produk yang benar setelah urutan berubah',
    (tester) async {
      final container = await _pumpCart(tester);
      final cart = container.read(cartProvider.notifier);

      await tester.tap(_tileAction('roti', 'Hapus item'));
      await tester.pumpAndSettle();
      cart.addItem(cartFixtureItems[1].product);
      await tester.pumpAndSettle();
      expect(container.read(cartProvider).map((item) => item.product.id), [
        'kopi',
        'teh',
        'roti',
      ]);

      await tester.tap(_tileAction('teh', 'Tambah jumlah'));
      await tester.pumpAndSettle();
      await tester.tap(_tileAction('roti', 'Hapus item'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(cartProvider)
            .map((item) => (item.product.id, item.quantity)),
        [('kopi', 2), ('teh', 2)],
      );
    },
  );

  testWidgets('pilihan cepat dan pindah metode mempertahankan uang tunai', (
    tester,
  ) async {
    await _pumpCart(tester);
    await tester.tap(find.text('Rp 70.000'));
    await tester.pumpAndSettle();
    final amount = find.byType(TextField);
    final controller = tester.widget<TextField>(amount).controller;
    expect(controller?.text, 'Rp 70.000');

    await tester.tap(find.text('EDC'));
    await tester.pumpAndSettle();
    expect(amount, findsNothing);
    await tester.tap(find.text('Tunai'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amount).controller, same(controller));
    expect(controller?.text, 'Rp 70.000');
  });

  testWidgets('preset nama pesanan memakai controller yang sama dalam sheet', (
    tester,
  ) async {
    await _pumpCart(tester);
    final hold = find.byTooltip('Simpan Pesanan (Hold)');
    final name = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'contoh: Meja 3, Kak Budi, dll',
    );

    await tester.tap(hold);
    await tester.pumpAndSettle();
    final controller = tester.widget<TextField>(name).controller;
    await tester.tap(find.text('Meja 2'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(name).controller, same(controller));
    expect(controller?.text, 'Meja 2');

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    await tester.tap(hold);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(name).controller, isNot(same(controller)));
    expect(tester.widget<TextField>(name).controller?.text, isEmpty);
  });
}
