import 'dart:async';

import 'package:etoong/models/product_category.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/screens/products/manage_product_categories_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Categories extends ProductCategoriesNotifier {
  List<ProductCategory> rows = [];
  bool fail = false;
  Future<List<ProductCategory>>? pending;

  @override
  Future<List<ProductCategory>> build() async {
    if (fail) {
      throw const PostgrestException(code: '42501', message: 'raw_internal');
    }
    return pending ?? rows;
  }

  @override
  Future<void> createCategory(String name) async {
    if (rows.any((row) => row.name == name)) {
      throw const PostgrestException(
        code: '23505',
        message: 'Nama kategori sudah dipakai.',
      );
    }
    rows = [...rows, ProductCategory(id: 'baru', name: name, productCount: 0)];
    state = AsyncData(rows);
  }

  @override
  Future<void> renameCategory(String id, String name) async {
    rows = [
      for (final row in rows)
        if (row.id == id)
          ProductCategory(
            id: id,
            name: name,
            isActive: row.isActive,
            productCount: 3,
          )
        else
          row,
    ];
    state = AsyncData(rows);
  }

  @override
  Future<void> setCategoryActive(String id, bool active) async {
    rows = [
      for (final row in rows)
        if (row.id == id)
          ProductCategory(
            id: id,
            name: row.name,
            isActive: active,
            productCount: row.productCount,
          )
        else
          row,
    ];
    state = AsyncData(rows);
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Categories categories, {
  double scale = 1,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        activeBranchNameProvider.overrideWithValue('Outlet Uji'),
        productCategoriesProvider.overrideWith(() => categories),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ManageProductCategoriesScreen(),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  testWidgets('tambah, ubah, nonaktif, dan aktifkan dari layar kategori', (
    tester,
  ) async {
    await _mount(tester, _Categories());
    expect(find.text('Belum ada kategori produk.'), findsOneWidget);
    await tester.tap(find.text('Tambah kategori'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Minuman');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Minuman'), findsOneWidget);
    await tester.tap(find.text('Ubah nama'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Minuman dingin');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('3 produk di outlet ini'), findsOneWidget);
    await tester.tap(find.text('Nonaktifkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
    await tester.pumpAndSettle();
    expect(find.text('Nonaktif'), findsOneWidget);
    await tester.tap(find.text('Aktifkan kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Aktif'), findsOneWidget);
  });

  testWidgets('galat dapat dicoba lagi dan tidak membuka teks server', (
    tester,
  ) async {
    final categories = _Categories()..fail = true;
    await _mount(tester, categories);
    expect(find.textContaining('raw_internal'), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
    categories.fail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada kategori produk.'), findsOneWidget);
  });

  testWidgets('duplikat mempertahankan isian dan Escape menutup dialog', (
    tester,
  ) async {
    final categories = _Categories()
      ..rows = [const ProductCategory(id: 'satu', name: 'Minuman')];
    await _mount(tester, categories);
    await tester.tap(find.text('Tambah kategori'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Minuman');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Nama kategori sudah dipakai.'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller?.text,
      'Minuman',
    );
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Minuman'), findsOneWidget);
  });

  testWidgets('tambah kategori terkunci sampai daftar selesai dimuat', (
    tester,
  ) async {
    final pending = Completer<List<ProductCategory>>();
    await _mount(
      tester,
      _Categories()..pending = pending.future,
      settle: false,
    );
    final add = find.widgetWithText(FilledButton, 'Tambah kategori');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada kategori produk.'), findsOneWidget);
    expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
  });

  for (final width in [320.0, 360.0, 390.0, 600.0, 900.0, 1200.0, 844.0]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('kategori muat pada $width dp, teks $scale', (tester) async {
        await tester.binding.setSurfaceSize(
          Size(width, width == 844 ? 390 : 780),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final categories = _Categories()
          ..rows = [
            const ProductCategory(
              id: 'id',
              name:
                  'Minuman dingin dengan nama yang panjang untuk beberapa cabang',
              isActive: false,
              productCount: 123,
            ),
          ];
        await _mount(tester, categories, scale: scale);
        expect(find.text('Kategori Produk · Outlet Uji'), findsOneWidget);
        await tester.ensureVisible(find.text('Ubah nama'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ubah nama'));
        await tester.pumpAndSettle();
        expect(find.byType(TextFormField), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
