import 'package:etoong/features/business_onboarding/widgets/searchable_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(640, 320),
    const Size(800, 1280),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('picker 120 pilihan pada $size, skala $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        String? result;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showSearchablePicker<String>(
                      context: context,
                      title: 'Pilih kota atau kabupaten',
                      items: List.generate(120, (index) => 'Kota $index'),
                      labelOf: (value) => value,
                      valueOf: (value) => value,
                    );
                  },
                  child: const Text('Buka'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Buka'));
        await tester.pumpAndSettle();

        final header = find.text('Pilih kota atau kabupaten');
        final search = find.byType(TextField);
        final row = find.ancestor(
          of: find.text('Kota 0'),
          matching: find.byType(InkWell),
        );
        for (final target in [find.byTooltip('Tutup'), search, row]) {
          expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
        }
        final headerAt = tester.getTopLeft(header);
        final searchAt = tester.getTopLeft(search);
        await tester.dragFrom(tester.getCenter(row), const Offset(0, -180));
        await tester.pumpAndSettle();
        expect(find.text('Kota 0').hitTestable(), findsNothing);
        expect(tester.getTopLeft(header), headerAt);
        expect(tester.getTopLeft(search), searchAt);
        expect(search.hitTestable(), findsOneWidget);

        tester.view.viewInsets = FakeViewPadding(
          bottom: size.height == 320 ? 210 : 240,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(search);
        await tester.enterText(search, 'Kota 119');
        await tester.pumpAndSettle();
        final clearSize = tester.getSize(find.byTooltip('Hapus pencarian'));
        expect(clearSize.width, greaterThanOrEqualTo(48));
        expect(clearSize.height, greaterThanOrEqualTo(48));
        final choice = find.descendant(
          of: find.byType(InkWell),
          matching: find.text('Kota 119'),
        );
        await tester.ensureVisible(choice);
        await tester.pumpAndSettle();
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(result, 'Kota 119');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
