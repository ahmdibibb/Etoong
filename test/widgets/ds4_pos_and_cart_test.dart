import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:etoong/screens/pos/pos_screen.dart';
import 'package:etoong/screens/pos/widgets/cart_panel.dart';
import 'package:etoong/screens/pos/widgets/open_cash_register_popup.dart';
import 'package:etoong/screens/pos/widgets/product_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

class _SettingsNotifier extends SettingsNotifier {
  _SettingsNotifier({this.inventoryEnabled = true, this.taxEnabled = true});

  final bool inventoryEnabled;
  final bool taxEnabled;

  @override
  SettingsState build() => SettingsState.initial().copyWith(
    inventoryEnabled: inventoryEnabled,
    taxEnabled: taxEnabled,
    taxRate: 10,
  );
}

class _CategoriesNotifier extends ProductCategoriesNotifier {
  @override
  Future<List<ProductCategory>> build() async => const [];
}

class _SavedOrderNotifier extends SavedOrderNotifier {
  @override
  List<SavedOrder> build() => const [];
}

class _InitialCartNotifier extends CartNotifier {
  _InitialCartNotifier(this._initial);

  final List<CartItem> _initial;

  @override
  List<CartItem> build() => List.of(_initial);
}

const _user = User(
  id: 'kasir-1',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-01-15T00:00:00Z',
);

const _register = Register(
  id: 'reg-1',
  storeId: 'store-1',
  code: 'K01',
  name: 'Kasir Utama',
  isActive: true,
);

final _shift = CashShift(
  id: 'shift-1',
  storeId: 'store-1',
  registerId: 'reg-1',
  shiftNumber: 'S1',
  status: 'open',
  openingCash: 100000,
  openedBy: 'kasir-1',
  openedAt: DateTime.utc(2026, 1, 15, 1),
);

List<Product> _catalog(int count) {
  final now = DateTime.utc(2026, 1, 15);
  return [
    for (var i = 0; i < count; i++)
      Product(
        id: 'p-$i',
        name: i == 0
            ? 'Kopi Susu Gula Aren Spesial'
            : i == 1
            ? 'Roti Bakar Cokelat Keju'
            : 'Menu Hemat Nomor ${i + 1}',
        category: i.isEven ? 'Minuman' : 'Makanan',
        price: 15000 + ((i % 5) * 2000),
        currentStock: 20,
        trackStock: i == 0,
        createdAt: now,
        updatedAt: now,
      ),
  ];
}

Future<ProviderContainer> _pumpPos(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  List<Product>? products,
  List<CartItem> initialCart = const [],
  bool inventoryEnabled = true,
  bool taxEnabled = true,
  CashRegisterStatus? registerStatus,
  bool withCartRoute = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      currentUserProvider.overrideWithValue(_user),
      currentUserIdProvider.overrideWithValue(_user.id),
      isOfflineProvider.overrideWithValue(false),
      storeAccessProvider.overrideWith(
        () => _AccessNotifier(StoreRole.cashier, const {
          Perm.posSell,
          Perm.posDiscount,
          Perm.shiftOpen,
        }),
      ),
      settingsProvider.overrideWith(
        () => _SettingsNotifier(
          inventoryEnabled: inventoryEnabled,
          taxEnabled: taxEnabled,
        ),
      ),
      activeProductsProvider.overrideWithValue(
        AsyncData(products ?? _catalog(6)),
      ),
      productCategoriesProvider.overrideWith(_CategoriesNotifier.new),
      savedOrdersProvider.overrideWith(_SavedOrderNotifier.new),
      cartProvider.overrideWith(() => _InitialCartNotifier(initialCart)),
      blockedCartProductIdsProvider.overrideWithValue(const {}),
      cashRegisterStatusProvider.overrideWithValue(
        registerStatus ??
            CashRegisterStatus(
              CashRegisterMode.open,
              register: _register,
              shift: _shift,
            ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);

  Widget app;
  if (withCartRoute) {
    final router = GoRouter(
      initialLocation: '/pos',
      routes: [
        GoRoute(path: '/pos', builder: (_, _) => const PosScreen()),
        GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      ],
    );
    app = MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    );
  } else {
    app = MaterialApp(
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const PosScreen(),
    );
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: app),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('DS-4 4-1 ProductCard & rebuild isolation', () {
    testWidgets(
      'kartu awal standar 12dp hairline, dipilih border 2dp #2563EB tint #EFF6FF, stepper 48dp & aksi keranjang sama',
      (tester) async {
        final container = await _pumpPos(
          tester,
          size: const Size(393, 851),
          products: _catalog(4),
        );

        final firstCard = find.byType(ProductCard).first;
        // qty = 0: kartu putih radius 12 border 1px border, inisial fallback di surfaceMuted
        final cardContainerBefore = tester.widget<AnimatedContainer>(
          find.descendant(
            of: firstCard,
            matching: find.byType(AnimatedContainer),
          ),
        );
        expect(cardContainerBefore.duration, const Duration(milliseconds: 120));
        final decBefore = cardContainerBefore.decoration! as BoxDecoration;
        expect(decBefore.color, AppColors.surface);
        expect(decBefore.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
        final borderBefore = decBefore.border! as Border;
        expect(borderBefore.top.color, AppColors.border);
        expect(borderBefore.top.width, 1.0);

        // Fallback tipografis inisial di surfaceMuted (#F1F5F9)
        expect(
          find.descendant(of: firstCard, matching: find.text('KS')),
          findsOneWidget,
        );

        // Harga priceMd tnum & nama maxLines 2
        final priceWidget = tester.widget<Text>(
          find.descendant(of: firstCard, matching: find.text('Rp 15.000')),
        );
        expect(priceWidget.style?.fontSize, AppTextStyles.priceMd.fontSize);
        expect(
          priceWidget.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        final nameWidget = tester.widget<Text>(
          find.descendant(
            of: firstCard,
            matching: find.text('Kopi Susu Gula Aren Spesial'),
          ),
        );
        expect(nameWidget.maxLines, 2);

        // Ketuk kartu -> tambah 1 via _addToCart
        await tester.tap(find.text('Kopi Susu Gula Aren Spesial'));
        await tester.pumpAndSettle();

        expect(container.read(cartProvider).single.quantity, 1);

        final cardContainerSelected = tester.widget<AnimatedContainer>(
          find.descendant(
            of: firstCard,
            matching: find.byType(AnimatedContainer),
          ),
        );
        final decSelected = cardContainerSelected.decoration! as BoxDecoration;
        expect(decSelected.color, AppColors.accentSurface);
        final borderSelected = decSelected.border! as Border;
        expect(borderSelected.top.color, AppColors.accent);
        expect(borderSelected.top.width, 2.0);

        // Tombol stepper "- qty +" area sentuh >= 48dp
        final plusBtn = find.descendant(
          of: firstCard,
          matching: find.byTooltip('Tambah jumlah'),
        );
        final minusBtn = find.descendant(
          of: firstCard,
          matching: find.byTooltip('Hapus item'),
        );
        expect(plusBtn, findsOneWidget);
        expect(minusBtn, findsOneWidget);
        expect(tester.getSize(plusBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(plusBtn).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(minusBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(minusBtn).height, greaterThanOrEqualTo(48));

        // Tap "+" -> qty menjadi 2
        await tester.tap(plusBtn);
        await tester.pumpAndSettle();
        expect(container.read(cartProvider).single.quantity, 2);

        // Tap "-" saat qty 2 -> qty kembali 1
        final decBtn = find.descendant(
          of: firstCard,
          matching: find.byTooltip('Kurangi jumlah'),
        );
        await tester.tap(decBtn);
        await tester.pumpAndSettle();
        expect(container.read(cartProvider).single.quantity, 1);

        // Tap "-" saat qty 1 -> menghapus item persis seperti di keranjang
        await tester.tap(
          find.descendant(
            of: firstCard,
            matching: find.byTooltip('Hapus item'),
          ),
        );
        await tester.pumpAndSettle();
        expect(container.read(cartProvider), isEmpty);
      },
    );

    testWidgets(
      'produk nonaktif dan stok habis tidak menampilkan stepper dan tidak bisa ditambah',
      (tester) async {
        final now = DateTime.utc(2026, 1, 15);
        final products = [
          Product(
            id: 'empty',
            name: 'Es Teh Habis',
            category: 'Minuman',
            price: 8000,
            currentStock: 0,
            trackStock: true,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
          Product(
            id: 'inactive',
            name: 'Menu Nonaktif',
            category: 'Makanan',
            price: 12000,
            currentStock: 10,
            trackStock: false,
            isActive: false,
            createdAt: now,
            updatedAt: now,
          ),
        ];

        final container = await _pumpPos(
          tester,
          size: const Size(393, 851),
          products: products,
        );

        expect(find.byTooltip('Tambah jumlah'), findsNothing);
        await tester.tap(find.text('Es Teh Habis'));
        await tester.pumpAndSettle();
        expect(container.read(cartProvider), isEmpty);

        // Uji langsung ProductCard dengan product.isActive = false
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cartProvider.overrideWith(() => _InitialCartNotifier(const [])),
              settingsProvider.overrideWith(() => _SettingsNotifier()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: ProductCard(product: products[1], onAdd: () {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Tambah jumlah'), findsNothing);
        expect(find.byIcon(Icons.add_rounded), findsNothing);
      },
    );

    testWidgets(
      'katalog besar 200 produk: select() hanya me-rebuild 1 kartu terkait & bebas jank',
      (tester) async {
        final products = _catalog(200);
        final container = await _pumpPos(
          tester,
          size: const Size(1280, 800),
          products: products,
          initialCart: [CartItem(product: products[0], quantity: 1)],
        );

        var cardRebuilds = 0;
        final prev = debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          if (element.widget is ProductCard) {
            cardRebuilds++;
          }
          prev?.call(element, builtOnce);
        };
        addTearDown(() => debugOnRebuildDirtyWidget = prev);

        final sw = Stopwatch()..start();
        for (var i = 0; i < 5; i++) {
          await tester.tap(
            find.descendant(
              of: find.byType(ProductCard).first,
              matching: find.byTooltip('Tambah jumlah'),
            ),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        sw.stop();

        expect(container.read(cartProvider).single.quantity, 6);
        // 5 perubahan pada 1 item hanya boleh me-rebuild kartu item tsb (<= 10), bukan seluruh grid!
        expect(cardRebuilds, lessThanOrEqualTo(6));
        expect(sw.elapsedMilliseconds, lessThan(2000));
      },
    );
  });

  group('DS-4 4-2 CartPanel tablet', () {
    testWidgets(
      'CartPanel memakai hairline 1dp antar item, tanpa kartu bersarang, total priceLg tnum, Bayar navy radius 10 tinggi >= 52',
      (tester) async {
        final items = _catalog(2);
        await _pumpPos(
          tester,
          size: const Size(1280, 800),
          products: items,
          initialCart: [
            CartItem(product: items[0], quantity: 2),
            CartItem(product: items[1], quantity: 1),
          ],
        );

        final panel = find.byType(CartPanel);
        expect(panel, findsOneWidget);
        expect(tester.getSize(panel).width, lessThanOrEqualTo(380));

        // Hairline Divider(color: AppColors.border) antar item di panel
        expect(
          find.descendant(
            of: panel,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Divider && w.height == 1 && w.color == AppColors.border,
            ),
          ),
          findsAtLeastNWidgets(3),
        );

        // Total priceLg tnum
        final totalWidget = tester.widget<Text>(
          find.descendant(of: panel, matching: find.text('Rp 51.700')),
        );
        expect(totalWidget.style?.fontSize, AppTextStyles.priceLg.fontSize);
        expect(
          totalWidget.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        // Tombol Bayar full-width #1A2B48 radius 10 tinggi >= 52
        final bayarBtnFinder = find.descendant(
          of: panel,
          matching: find.widgetWithText(ElevatedButton, 'Bayar'),
        );
        expect(bayarBtnFinder, findsOneWidget);
        expect(tester.getSize(bayarBtnFinder).height, greaterThanOrEqualTo(52));
        expect(tester.getSize(bayarBtnFinder).width, greaterThanOrEqualTo(300));
        final btnStyle = tester.widget<ElevatedButton>(bayarBtnFinder).style!;
        expect(
          btnStyle.backgroundColor?.resolve({}),
          AppColors.primary,
        );
        expect(
          btnStyle.shape?.resolve({}),
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
        );
      },
    );
  });

  group('DS-4 4-3 Sticky checkout bar HP', () {
    testWidgets(
      'muncul "N item · Rp X" & Lanjut saat isi, tersembunyi saat kosong/keyboard, tidak menutupi baris terakhir, navigasi ke CartScreen',
      (tester) async {
        final products = _catalog(20);
        final container = await _pumpPos(
          tester,
          size: const Size(360, 800),
          products: products,
          withCartRoute: true,
        );

        // Kosong: tersembunyi
        expect(find.text('Lanjut'), findsNothing);

        // Tambah 2 item dari kartu pertama
        await tester.tap(find.text('Kopi Susu Gula Aren Spesial'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(ProductCard).first,
            matching: find.byTooltip('Tambah jumlah'),
          ),
        );
        await tester.pumpAndSettle();
        expect(container.read(cartItemCountProvider), 2);

        // Sticky bar tampil: "2 item · Rp 30.000" & tombol "Lanjut"
        expect(find.text('2 item · Rp 30.000'), findsOneWidget);
        final lanjutBtn = find.widgetWithText(FilledButton, 'Lanjut');
        expect(lanjutBtn, findsOneWidget);
        expect(tester.getSize(lanjutBtn).height, greaterThanOrEqualTo(48));

        // Keyboard terbuka (portrait): sticky bar tersembunyi
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        expect(find.text('Lanjut'), findsNothing);

        // Keyboard tertutup: sticky bar kembali tampil
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(find.text('Lanjut'), findsOneWidget);

        // Grid memiliki padding bawah sehingga baris terakhir tidak tertutup sticky bar
        await tester.scrollUntilVisible(
          find.text('Menu Hemat Nomor 20'),
          300,
          scrollable: find.descendant(
            of: find.byType(GridView),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        final lastCardRect = tester.getRect(
          find.ancestor(
            of: find.text('Menu Hemat Nomor 20'),
            matching: find.byType(ProductCard),
          ),
        );
        final stickyBarFinder = find.ancestor(
          of: find.text('Lanjut'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                ((w.decoration as BoxDecoration).boxShadow?.isNotEmpty ??
                    false),
          ),
        );
        expect(stickyBarFinder, findsAtLeastNWidgets(1));
        final stickyBarTop = tester.getTopLeft(stickyBarFinder.first).dy;
        expect(lastCardRect.bottom, lessThanOrEqualTo(stickyBarTop + 1));

        // Ketuk "Lanjut" membuka CartScreen lewat rute yang sama (/cart)
        await tester.tap(lanjutBtn);
        await tester.pumpAndSettle();
        expect(find.byType(CartScreen), findsOneWidget);
      },
    );
  });

  group('DS-4 4-4 & 4-5 CartScreen, OpenCashRegisterPopup & dialog POS', () {
    testWidgets(
      'CartScreen memakai Bayar navy radius 10 tnum & hairline antar baris',
      (tester) async {
        final items = _catalog(2);
        tester.view.physicalSize = const Size(393, 851);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserProvider.overrideWithValue(_user),
              cartProvider.overrideWith(
                () => _InitialCartNotifier([
                  CartItem(product: items[0], quantity: 2),
                  CartItem(product: items[1], quantity: 1),
                ]),
              ),
              settingsProvider.overrideWith(() => _SettingsNotifier()),
              storeAccessProvider.overrideWith(
                () => _AccessNotifier(StoreRole.cashier, const {
                  Perm.posSell,
                  Perm.posDiscount,
                }),
              ),
              blockedCartProductIdsProvider.overrideWithValue(const {}),
              cashRegisterStatusProvider.overrideWithValue(
                CashRegisterStatus(
                  CashRegisterMode.open,
                  register: _register,
                  shift: _shift,
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CartScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final bayarBtn = find.ancestor(
          of: find.textContaining('Bayar '),
          matching: find.byType(ElevatedButton),
        );
        expect(bayarBtn, findsOneWidget);
        expect(tester.getSize(bayarBtn).height, greaterThanOrEqualTo(52));
        final btnStyle = tester.widget<ElevatedButton>(bayarBtn).style!;
        expect(btnStyle.backgroundColor?.resolve({}), AppColors.primary);
        expect(
          btnStyle.shape?.resolve({}),
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
        );

        final payText = tester.widget<Text>(find.textContaining('Bayar '));
        expect(
          payText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      },
    );

    testWidgets(
      'OpenCashRegisterPopup dialog radius 16 dan semua tombol radius 10 (bukan pill)',
      (tester) async {
        await _pumpPos(
          tester,
          size: const Size(393, 851),
          registerStatus: const CashRegisterStatus(
            CashRegisterMode.closed,
            register: _register,
          ),
        );

        final dialogFinder = find.descendant(
          of: find.byType(OpenCashRegisterPopup),
          matching: find.byType(AlertDialog),
        );
        expect(dialogFinder, findsOneWidget);
        final dialog = tester.widget<AlertDialog>(dialogFinder);
        expect(
          dialog.shape,
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusXl),
          ),
        );

        final expectedBtnShape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        );
        for (final label in ['Nanti', 'Isi modal awal', 'Buka Kasir']) {
          final btn = find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          );
          expect(btn, findsOneWidget);
          final widget = tester.widget<ButtonStyleButton>(btn);
          expect(widget.style?.shape?.resolve({}), expectedBtnShape);
        }
      },
    );
  });

  group('DS-4 Matriks Ukuran & Skala Teks', () {
    for (final size in [
      const Size(360, 800),
      const Size(393, 851),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets(
          'PosScreen bebas overflow di ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            final products = _catalog(4);
            await _pumpPos(
              tester,
              size: size,
              textScale: scale,
              products: products,
              initialCart: [CartItem(product: products[0], quantity: 1)],
            );

            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
