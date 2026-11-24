import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final cartFixtureItems = [
  for (final (id, name, price, quantity) in [
    ('kopi', 'Kopi Susu', 20000, 2),
    ('roti', 'Roti Bakar', 15000, 1),
    ('teh', 'Teh Melati', 5000, 1),
  ])
    CartItem(
      product: Product(
        id: id,
        name: name,
        category: 'Menu',
        price: price,
        currentStock: 10,
        trackStock: true,
        createdAt: DateTime.utc(2026, 1, 15),
        updatedAt: DateTime.utc(2026, 1, 15),
      ),
      quantity: quantity,
    ),
];

class _FixtureCart extends CartNotifier {
  @override
  List<CartItem> build() => List.of(cartFixtureItems);
}

class _FixtureSettings extends SettingsNotifier {
  _FixtureSettings(this.paperSize);

  final String? paperSize;

  @override
  SettingsState build() => SettingsState.initial().copyWith(
    taxEnabled: true,
    taxRate: 10,
    paperSize: paperSize,
  );
}

class _FixtureAccess extends StoreAccessNotifier {
  _FixtureAccess(this.canDiscount);

  final bool canDiscount;

  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: StoreRole.cashier,
    permissions: {Perm.posSell, if (canDiscount) Perm.posDiscount},
  );
}

Future<ProviderContainer> cartFixtureContainer({
  User? user,
  String? paperSize,
  bool canDiscount = false,
  List<Override> overrides = const [],
}) async {
  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(user),
      cartProvider.overrideWith(_FixtureCart.new),
      settingsProvider.overrideWith(() => _FixtureSettings(paperSize)),
      storeAccessProvider.overrideWith(() => _FixtureAccess(canDiscount)),
      blockedCartProductIdsProvider.overrideWithValue(const {}),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);
  return container;
}
