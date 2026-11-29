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

    testWidgets(
      'sisi terpendek dibaca dari display, bukan physicalSize',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(360, 800);
        tester.view.display.devicePixelRatio = 2.0;
        tester.view.display.size = const Size(2560, 1600);
        addTearDown(tester.view.reset);

        expect(OrientationPolicy.deviceShortestSide(tester.view), 800.0);
      },
    );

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

      tester.view.display.devicePixelRatio = 2.75;
      tester.view.display.size = const Size(1080, 2400);
      addTearDown(tester.view.reset);
      await OrientationPolicy.apply(tester.view);

      tester.view.display.devicePixelRatio = 2.0;
      tester.view.display.size = const Size(2560, 1600);
      await OrientationPolicy.apply(tester.view);

      tester.view.display.devicePixelRatio = 2.0;
      tester.view.display.size = const Size(1200, 1600);
      await OrientationPolicy.apply(tester.view);

      tester.view.display.devicePixelRatio = 2.0;
      tester.view.display.size = const Size(1199, 1600);
      await OrientationPolicy.apply(tester.view);

      expect(calls, [
        ['DeviceOrientation.portraitUp'],
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
        ['DeviceOrientation.portraitUp'],
      ]);
    });

    testWidgets(
      'view dengan physicalSize nol tidak meminta portrait pada tablet',
      (tester) async {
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

        tester.view.display.devicePixelRatio = 2.0;
        tester.view.display.size = const Size(2560, 1600);
        tester.view.devicePixelRatio = 2.0;
        tester.view.physicalSize = Size.zero;
        addTearDown(tester.view.reset);

        await OrientationPolicy.apply(tester.view);

        expect(calls, [
          ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
        ]);
      },
    );

    testWidgets(
      'view dengan ukuran display nol atau tidak valid tidak memanggil setPreferredOrientations',
      (tester) async {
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

        tester.view.display.devicePixelRatio = 2.0;
        tester.view.display.size = Size.zero;
        addTearDown(tester.view.reset);
        await OrientationPolicy.apply(tester.view);

        tester.view.display.devicePixelRatio = 0;
        tester.view.display.size = const Size(2560, 1600);
        await OrientationPolicy.apply(tester.view);
        tester.view.reset();

        expect(calls, isEmpty);
      },
    );
  });
}
