import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  VoidCallback? tapOf(WidgetTester tester, Finder finder) => tester
      .widget<InkWell>(
        find.descendant(of: finder, matching: find.byType(InkWell)),
      )
      .onTap;

  for (final automatic in [true, false]) {
    testWidgets('baris C, 0, hapus dan mode otomatis=$automatic', (
      tester,
    ) async {
      final submitted = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinPad(
              submitOnComplete: automatic,
              onPinSubmitted: submitted.add,
            ),
          ),
        ),
      );
      final clear = find.byTooltip('Hapus semua');
      final zero = find.widgetWithText(InkWell, '0');
      final back = find.byTooltip('Hapus digit');
      final next = find.widgetWithText(FilledButton, 'Lanjut');
      expect(clear, findsOneWidget);
      expect(tester.getCenter(clear).dy, tester.getCenter(zero).dy);
      expect(tester.getCenter(back).dy, tester.getCenter(zero).dy);
      expect(tester.getCenter(clear).dx, lessThan(tester.getCenter(zero).dx));
      expect(tester.getCenter(zero).dx, lessThan(tester.getCenter(back).dx));
      expect(next, automatic ? findsNothing : findsOneWidget);
      expect(tapOf(tester, clear), isNull);
      expect(tapOf(tester, back), isNull);
      if (!automatic) {
        expect(tester.widget<FilledButton>(next).onPressed, isNull);
      }
      await tester.tap(find.text('9'));
      await tester.pump();
      expect(tapOf(tester, clear), isNotNull);
      expect(tapOf(tester, back), isNotNull);
      await tester.tap(clear);
      await tester.pump();
      expect(tapOf(tester, clear), isNull);
      expect(tapOf(tester, back), isNull);
      for (final digit in '12345'.split('')) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      if (!automatic) {
        expect(tester.widget<FilledButton>(next).onPressed, isNull);
      }
      await tester.tap(find.text('6'));
      await tester.pump();
      if (!automatic) {
        expect(submitted, isEmpty);
        expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
        await tester.tap(next);
        await tester.pump();
      }
      expect(submitted, ['123456']);
    });
  }

  testWidgets('loading menonaktifkan hapus dan menampilkan status', (
    tester,
  ) async {
    Widget pad(bool loading) => MaterialApp(
      home: Scaffold(
        body: PinPad(
          isLoading: loading,
          submitOnComplete: true,
          onPinSubmitted: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(pad(false));
    await tester.tap(find.text('1'));
    await tester.pump();
    expect(tapOf(tester, find.byTooltip('Hapus semua')), isNotNull);

    await tester.pumpWidget(pad(true));
    await tester.pump();
    expect(tapOf(tester, find.byTooltip('Hapus semua')), isNull);
    expect(tapOf(tester, find.byTooltip('Hapus digit')), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
