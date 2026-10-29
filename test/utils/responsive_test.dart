import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/utils/responsive.dart';

/// Membangun context nyata di bawah MediaQuery berukuran tertentu, lalu
/// membaca setiap getter extension dari situ.
Future<Map<String, bool>> _probe(WidgetTester tester, Size size) async {
  late Map<String, bool> result;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size),
      child: Builder(
        builder: (context) {
          result = {
            'isTablet': context.isTablet,
            'isTabletLandscape': context.isTabletLandscape,
            'isLargeTablet': context.isLargeTablet,
            'isLandscape': context.isLandscape,
          };
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return result;
}

void main() {
  group('ResponsiveContext', () {
    testWidgets('ponsel portrait 390x844 bukan tablet', (tester) async {
      final r = await _probe(tester, const Size(390, 844));
      expect(r['isTablet'], isFalse);
      expect(r['isTabletLandscape'], isFalse);
      expect(r['isLargeTablet'], isFalse);
    });

    testWidgets('ponsel landscape 844x390 tetap bukan tablet', (tester) async {
      final r = await _probe(tester, const Size(844, 390));
      expect(r['isTablet'], isFalse,
          reason: 'shortestSide 390 < 600, jadi lebar besar tidak menjadikannya tablet');
      expect(r['isLandscape'], isTrue);
      expect(r['isTabletLandscape'], isFalse);
    });

    testWidgets('tablet portrait 800x1280 tetap tablet', (tester) async {
      final r = await _probe(tester, const Size(800, 1280));
      expect(r['isTablet'], isTrue,
          reason: 'shortestSide 800 >= 600 meski tidak landscape');
      expect(r['isLandscape'], isFalse);
      expect(r['isTabletLandscape'], isFalse);
      expect(r['isLargeTablet'], isFalse);
    });

    testWidgets('tablet landscape 1280x800 tablet + landscape', (tester) async {
      final r = await _probe(tester, const Size(1280, 800));
      expect(r['isTablet'], isTrue);
      expect(r['isTabletLandscape'], isTrue);
      expect(r['isLargeTablet'], isFalse,
          reason: 'shortestSide 800 < 900, jadi belum kategori tablet besar');
    });

    testWidgets('tablet landscape lebar 1400x1000 tablet besar', (tester) async {
      final r = await _probe(tester, const Size(1400, 1000));
      expect(r['isTabletLandscape'], isTrue);
      expect(r['isLargeTablet'], isTrue);
    });

    testWidgets('mini tablet 600x960 tepat di ambang tablet', (tester) async {
      final r = await _probe(tester, const Size(960, 600));
      expect(r['isTablet'], isTrue);
    });

    testWidgets('tablet besar 2560x1600 tetap tablet', (tester) async {
      final r = await _probe(tester, const Size(2560, 1600));
      expect(r['isTabletLandscape'], isTrue);
      expect(r['isLargeTablet'], isTrue);
    });
  });
}
