import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/utils/orientation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OrientationPolicy', () {
    test('ponsel dikunci portrait saja', () {
      expect(
        OrientationPolicy.orientationsForSide(390),
        [DeviceOrientation.portraitUp],
      );
    });

    test('ponsel tepat di bawah ambang tablet tetap portrait', () {
      expect(
        OrientationPolicy.orientationsForSide(AppTheme.kTabletBreakpoint - 0.1),
        [DeviceOrientation.portraitUp],
      );
    });

    test('tablet membuka landscape tapi portrait tetap boleh', () {
      final list = OrientationPolicy.orientationsForSide(800);
      expect(list.first, DeviceOrientation.landscapeLeft);
      expect(list, contains(DeviceOrientation.portraitUp));
      expect(list, isNot(contains(DeviceOrientation.portraitDown)));
    });

    test('tepat di ambang tablet sudah dianggap tablet', () {
      expect(
        OrientationPolicy.orientationsForSide(AppTheme.kTabletBreakpoint),
        contains(DeviceOrientation.landscapeRight),
      );
    });

    test('default tablet adalah landscape', () {
      expect(
        OrientationPolicy.defaultForSide(1280),
        DeviceOrientation.landscapeLeft,
      );
    });

    test('sisi terpendek dihitung dari ukuran fisik, bukan lebar', () {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      final expected = view.physicalSize.shortestSide / view.devicePixelRatio;
      expect(expected, lessThanOrEqualTo(800.0));
      expect(OrientationPolicy.deviceShortestSide(view), expected);
    });
  });
}
