import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/products/product_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: StoreRole.owner,
    permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
  );
}

class _Products extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => [_product];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(inventoryEnabled: true);
}

final _product = Product(
  id: 'product-1',
  name: 'Kopi Susu',
  category: 'Minuman',
  price: 15000,
  currentStock: 8,
  trackStock: true,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 2),
);

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  String? productId,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(null),
      settingsProvider.overrideWith(_Settings.new),
      storeAccessProvider.overrideWith(_Access.new),
      productsProvider.overrideWith(_Products.new),
    ],
  );
  addTearDown(container.dispose);
  await container.read(productsProvider.future);
  await container.read(storeAccessProvider.future);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ProductFormScreen(productId: productId),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const sizes = <Size>[
    Size(320, 640),
    Size(390, 844),
    Size(844, 390),
    Size(1024, 768),
  ];

  for (final size in sizes) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('isi form tetap terlihat dan tidak overflow '
          '${size.width.toInt()}x${size.height.toInt()} skala $scale', (
        tester,
      ) async {
        await _pump(tester, size: size, textScale: scale);

        // Bilah tombol bawah tidak boleh menelan seluruh layar: area gulir
        // harus punya tinggi nyata dan kolom pertama harus bisa disentuh.
        final scrollable = tester.getRect(find.byType(Scrollable).first);
        expect(scrollable.height, greaterThan(100));
        expect(
          find.widgetWithText(TextFormField, 'Nama produk').hitTestable(),
          findsOneWidget,
        );
        expect(find.text('Simpan produk'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('semua isian memakai gaya tema yang sama, tanpa garis bawah', (
    tester,
  ) async {
    await _pump(tester, size: const Size(390, 844), productId: 'product-1');

    final decorators = tester.widgetList<InputDecorator>(
      find.byType(InputDecorator),
    );
    expect(decorators, isNotEmpty);
    for (final decorator in decorators) {
      expect(
        decorator.decoration.border,
        isNot(isA<UnderlineInputBorder>()),
        reason: 'isian ${decorator.decoration.labelText}',
      );
      expect(
        decorator.decoration.labelText,
        isNotNull,
        reason: 'setiap isian punya label tetap yang terbaca',
      );
    }
    expect(find.text('Simpan perubahan'), findsOneWidget);
  });
}
