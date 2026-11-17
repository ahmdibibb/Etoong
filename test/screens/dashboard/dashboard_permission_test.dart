import 'package:etoong/config/app_navigation.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role);

  final String? role;

  @override
  Future<StoreAccess> build() async {
    final selectedRole = role;
    if (selectedRole == null) {
      return Future.error(Exception('permission unavailable'));
    }
    return StoreAccess(
      role: selectedRole,
      permissions: Perm.rolePermissions[selectedRole]!.toSet(),
    );
  }
}

class _EmptyProductsNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const [];
}

class _OneProductNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => [
    Product(
      id: 'product-1',
      name: 'Kopi Susu',
      category: 'Minuman',
      price: 15000,
      currentStock: 5,
      trackStock: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 2),
    ),
  ];
}

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial();
}

StoreAccess _accessFor(String role) =>
    StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());

Future<void> _pumpEmptyDashboard(WidgetTester tester, String? role) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        productsProvider.overrideWith(_EmptyProductsNotifier.new),
        storeAccessProvider.overrideWith(() => _AccessNotifier(role)),
        settingsProvider.overrideWith(_SettingsNotifier.new),
        currentUserProvider.overrideWithValue(null),
        profileProvider.overrideWith(
          (ref) async => Profile(
            id: 'user-a',
            fullName: 'Pengguna Uji',
            email: 'user@example.com',
            storeId: 'store-a',
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        ),
      ],
      child: const MaterialApp(home: DashboardScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('dashboard shortcut catalog', () {
    test('owner and manager keep four operational shortcuts', () {
      for (final role in [StoreRole.owner, StoreRole.manager]) {
        expect(
          dashboardShortcutsFor(_accessFor(role)).map((item) => item.label),
          ['Kasir POS', 'Katalog', 'Shift Kasir', 'Riwayat'],
        );
      }
    });

    test('cashier keeps selling, shift, catalog, and own history', () {
      expect(
        dashboardShortcutsFor(
          _accessFor(StoreRole.cashier),
        ).map((item) => item.label),
        ['Kasir POS', 'Katalog', 'Shift Kasir', 'Riwayat'],
      );
    });

    test('warehouse sees catalog, purchasing, opname, and stock movement', () {
      expect(
        dashboardShortcutsFor(
          _accessFor(StoreRole.warehouse),
        ).map((item) => item.label),
        ['Katalog', 'Pembelian', 'Stok Opname', 'Mutasi Stok'],
      );
    });

    test('staff sees catalog, opname, stock movement, and attendance', () {
      expect(
        dashboardShortcutsFor(
          _accessFor(StoreRole.staff),
        ).map((item) => item.label),
        ['Katalog', 'Stok Opname', 'Mutasi Stok', 'Absensi'],
      );
    });

    test('loading access hides every shortcut', () {
      expect(dashboardShortcutsFor(null), isEmpty);
    });
  });

  group('empty dashboard add-product CTA', () {
    for (final role in [
      StoreRole.owner,
      StoreRole.manager,
      StoreRole.warehouse,
    ]) {
      testWidgets('$role sees the add-product CTA', (tester) async {
        await _pumpEmptyDashboard(tester, role);

        expect(find.text('Tambah produk'), findsOneWidget);
      });
    }

    for (final role in [StoreRole.cashier, StoreRole.staff]) {
      testWidgets('$role sees the empty state without a CTA', (tester) async {
        await _pumpEmptyDashboard(tester, role);

        expect(find.text('Tambahkan produk pertama'), findsOneWidget);
        expect(find.text('Tambah produk'), findsNothing);
      });
    }

    testWidgets('failed access loading hides the CTA', (tester) async {
      await _pumpEmptyDashboard(tester, null);

      expect(find.text('Tambahkan produk pertama'), findsOneWidget);
      expect(find.text('Tambah produk'), findsNothing);
    });

    testWidgets('failed access loading hides every role shortcut', (
      tester,
    ) async {
      await _pumpEmptyDashboard(tester, null);

      // Izin gagal dibaca bukan izin kosong: pintasan berizin harus hilang,
      // bukan diwarisi dari nilai lama.
      expect(find.text('Kasir POS'), findsNothing);
      expect(find.text('Katalog'), findsNothing);
      expect(find.text('Shift Kasir'), findsNothing);
      expect(find.text('Riwayat'), findsNothing);
    });

    testWidgets('refresh gagal tidak mempertahankan pintasan lama', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          productsProvider.overrideWith(_OneProductNotifier.new),
          storeAccessProvider.overrideWith(
            () => _AccessNotifier(StoreRole.owner),
          ),
          settingsProvider.overrideWith(_SettingsNotifier.new),
          currentUserProvider.overrideWithValue(null),
          profileProvider.overrideWith(
            (ref) async => Profile(
              id: 'user-a',
              fullName: 'Pengguna Uji',
              email: 'user@example.com',
              storeId: 'store-a',
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(storeAccessProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kasir POS'), findsOneWidget);

      // Nilai lama tetap ada di AsyncValue, tetapi pintasan harus hilang.
      container.read(storeAccessProvider.notifier).state = AsyncValue.error(
        Exception('permission unavailable'),
        StackTrace.empty,
      );
      await tester.pumpAndSettle();

      expect(container.read(storeAccessProvider).hasValue, isTrue);
      expect(find.text('Kasir POS'), findsNothing);
      expect(find.text('Katalog'), findsNothing);
    });
  });
}
