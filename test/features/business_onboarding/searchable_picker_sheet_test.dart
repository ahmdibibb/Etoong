import 'dart:ui' show Tristate;

import 'package:etoong/features/business_onboarding/widgets/searchable_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pk05_fixtures.dart';

class _Harness {
  String? result;
  bool closed = false;
}

const _items = <String>['fnb_cafe', 'fnb_food_stall', 'retail_grocery'];
final _catalog = buildCatalog();

Future<_Harness> _open(
  WidgetTester tester, {
  List<String> items = _items,
  String? selected,
  String? errorMessage,
}) async {
  final harness = _Harness();
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                harness.result = await showSearchablePicker<String>(
                  context: context,
                  title: 'Pilih jenis',
                  items: items,
                  labelOf: (code) => _catalog.typeByCode(code)!.label,
                  valueOf: (value) => value,
                  selectedValue: selected,
                  errorMessage: errorMessage,
                );
                harness.closed = true;
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
  return harness;
}

void main() {
  testWidgets('pencarian menyaring daftar tanpa peduli huruf besar-kecil', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text(cafeLabel), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'WARUNG');
    await tester.pumpAndSettle();

    expect(find.text(foodStallLabel), findsOneWidget);
    expect(find.text(cafeLabel), findsNothing);
  });

  testWidgets('keadaan kosong menyebut kata pencarian', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();

    expect(find.textContaining('Tidak ada hasil untuk "zzz"'), findsOneWidget);
  });

  testWidgets('memilih baris mengembalikan nilai', (tester) async {
    final harness = await _open(tester);
    await tester.tap(find.text(foodStallLabel));
    await tester.pumpAndSettle();

    expect(harness.closed, isTrue);
    expect(harness.result, 'fnb_food_stall');
    expect(find.text('Pilih jenis'), findsNothing);
  });

  testWidgets('tombol tutup menutup tanpa memilih', (tester) async {
    final harness = await _open(tester);
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    expect(harness.closed, isTrue);
    expect(harness.result, isNull);
  });

  testWidgets('Escape menutup modal tanpa memilih', (tester) async {
    final harness = await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(harness.closed, isTrue);
    expect(harness.result, isNull);
  });

  testWidgets('Enter memilih baris yang mendapat fokus lewat Tab', (
    tester,
  ) async {
    final harness = await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(harness.result, 'fnb_cafe');
  });

  testWidgets('baris terpilih ditandai centang dan Semantics selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _open(tester, selected: 'fnb_cafe');

    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text(cafeLabel),
          matching: find.byType(InkWell),
        ),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    final node = tester.getSemantics(find.text(cafeLabel));
    expect(node.flagsCollection.isSelected, Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('daftar kosong tanpa galat tidak membuka modal', (tester) async {
    final harness = await _open(tester, items: const []);

    expect(harness.closed, isTrue);
    expect(harness.result, isNull);
    expect(find.text('Pilih jenis'), findsNothing);
  });

  testWidgets('pesan galat ditampilkan di dalam modal', (tester) async {
    await _open(tester, items: const [], errorMessage: 'Daftar belum termuat');

    expect(find.text('Daftar belum termuat'), findsOneWidget);
  });

  testWidgets('baris memenuhi target sentuh minimal 48 dp', (tester) async {
    await _open(tester);
    final size = tester.getSize(
      find
          .ancestor(of: find.text(cafeLabel), matching: find.byType(InkWell))
          .first,
    );
    expect(size.height, greaterThanOrEqualTo(48));
  });
}
