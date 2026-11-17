import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/ticket_provider.dart';
import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _product = Product(
  id: 'product-1',
  name: 'Kopi Susu',
  category: 'Minuman',
  price: 20000,
  currentStock: 10,
  trackStock: true,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 2),
);

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => [CartItem(product: _product, quantity: 1)];
}

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(taxEnabled: true, taxRate: 11);
}

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.permissions);

  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: StoreRole.cashier, permissions: permissions);
}

Future<ProviderContainer> _pumpCart(
  WidgetTester tester, {
  required Set<String> permissions,
}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(null),
      cartProvider.overrideWith(_CartNotifier.new),
      settingsProvider.overrideWith(_SettingsNotifier.new),
      storeAccessProvider.overrideWith(() => _AccessNotifier(permissions)),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: CartScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder get _discountField => find.byWidgetPredicate(
  (widget) =>
      widget is TextField &&
      widget.decoration?.hintText == 'Diskon nominal (opsional)',
);

void main() {
  testWidgets('pos.discount menampilkan diskon dan bebas pajak', (
    tester,
  ) async {
    await _pumpCart(tester, permissions: {Perm.posSell, Perm.posDiscount});

    expect(_discountField, findsOneWidget);
    expect(find.text('Bebas Pajak (Tax Exempt)'), findsOneWidget);
  });

  testWidgets('tanpa pos.discount menyembunyikan diskon dan bebas pajak', (
    tester,
  ) async {
    await _pumpCart(tester, permissions: {Perm.posSell});

    expect(_discountField, findsNothing);
    expect(find.text('Bebas Pajak (Tax Exempt)'), findsNothing);
  });

  testWidgets('izin dicabut saat keranjang terbuka mereset diskon dan pajak', (
    tester,
  ) async {
    final container = await _pumpCart(
      tester,
      permissions: {Perm.posSell, Perm.posDiscount},
    );

    final discount = container.read(ticketDiscountProvider.notifier)
      ..setAmount(5000)
      ..setTaxExempt(isExempt: true, reason: 'Acara internal');
    await tester.pumpAndSettle();
    expect(container.read(ticketDiscountProvider).amount, 5000);
    expect(container.read(ticketDiscountProvider).isTaxExempt, isTrue);

    container.read(storeAccessProvider.notifier).state = AsyncValue.data(
      const StoreAccess(role: StoreRole.cashier, permissions: {Perm.posSell}),
    );
    await tester.pumpAndSettle();

    expect(container.read(ticketDiscountProvider).amount, 0);
    expect(container.read(ticketDiscountProvider).isTaxExempt, isFalse);
    expect(container.read(ticketDiscountProvider).taxExemptReason, isEmpty);
    expect(_discountField, findsNothing);
    expect(find.text('Bebas Pajak (Tax Exempt)'), findsNothing);
    expect(discount.state.isTaxExempt, isFalse);
  });

  testWidgets('izin gagal dibaca menyembunyikan diskon dan mereset tiket', (
    tester,
  ) async {
    final container = await _pumpCart(
      tester,
      permissions: {Perm.posSell, Perm.posDiscount},
    );

    container.read(ticketDiscountProvider.notifier).setAmount(5000);
    await tester.pumpAndSettle();
    expect(_discountField, findsOneWidget);

    // Refresh izin gagal: nilai lama masih tersimpan di AsyncValue, tetapi
    // gate harus fail-closed supaya diskon basi tidak ikut checkout.
    container.read(storeAccessProvider.notifier).state = AsyncValue.error(
      Exception('permission unavailable'),
      StackTrace.empty,
    );
    await tester.pumpAndSettle();

    expect(container.read(storeAccessProvider).hasValue, isTrue);
    expect(_discountField, findsNothing);
    expect(find.text('Bebas Pajak (Tax Exempt)'), findsNothing);
    expect(container.read(ticketDiscountProvider).amount, 0);
  });
}
