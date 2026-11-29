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

    test('tablet hanya membuka landscape kiri dan kanan tanpa portrait', () {
      expect(OrientationPolicy.orientationsForSide(800), [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    });

    test('tepat di ambang tablet sudah dianggap tablet', () {
      expect(
        OrientationPolicy.orientationsForSide(AppTheme.kTabletBreakpoint),
        [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ],
      );
    });

    test('default ponsel portrait dan default tablet landscape', () {
      expect(
        OrientationPolicy.defaultForSide(390),
        DeviceOrientation.portraitUp,
      );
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

    testWidgets('apply mengirim portraitUp untuk HP dan landscape untuk tablet', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <Object?>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      await OrientationPolicy.apply(tester.view);

      tester.view.physicalSize = const Size(1280, 800);
      await OrientationPolicy.apply(tester.view);

      expect(calls, [
        ['DeviceOrientation.portraitUp'],
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
      ]);
    });
  });
}
