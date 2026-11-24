import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/pos/cart_screen_fixture.dart';

// KARAKTERISASI: baseline RenderFlex pada master, bukan target layout.
const _overflowPixels = {
  'phone_1.0': ['25', '40', '48'],
  'phone_2.0': ['129', '153', '259', '265', '392', '50', '56'],
  'tablet_1.0': <String>[],
  'tablet_2.0': ['139', '145', '272', '33', '89', '9.9'],
};

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (device, size) in [
    ('phone', const Size(360, 800)),
    ('tablet', const Size(800, 1280)),
  ]) {
    for (final scale in [1.0, 2.0]) {
      final variant = '${device}_$scale';
      testWidgets('keranjang tunai $device skala $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final overflows = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (details) {
          final message = details.exceptionAsString().split('\n').first;
          if (message.startsWith('A RenderFlex overflowed by ')) {
            overflows.add(message);
          } else {
            previous?.call(details);
          }
        };
        addTearDown(() => FlutterError.onError = previous);

        final container = await cartFixtureContainer();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const CartScreen(),
            ),
          ),
        );
        await tester.pump();
        final exactCash = find.text('Pas');
        await tester.ensureVisible(exactCash);
        await tester.tap(exactCash);
        await tester.pump();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          'Rp 66.000',
        );
        await expectLater(
          find.byType(CartScreen),
          matchesGoldenFile('goldens/cart_$variant.png'),
        );
        expect(overflows..sort(), [
          for (final pixels in _overflowPixels[variant]!)
            'A RenderFlex overflowed by $pixels pixels on the right.',
        ]);
      });
    }
  }
}
