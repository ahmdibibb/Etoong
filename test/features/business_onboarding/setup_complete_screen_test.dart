import 'package:etoong/features/business_onboarding/screens/setup_complete_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<String>> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final navigations = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: SetupCompleteScreen(onNavigate: navigations.add),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return navigations;
}

void main() {
  testWidgets('berpindah sendiri ke dashboard setelah 2,5 detik', (
    tester,
  ) async {
    final navigations = await _pump(tester);

    expect(find.text('Sistem siap dipakai'), findsOneWidget);
    expect(navigations, isEmpty);

    await tester.pump(SetupCompleteScreen.autoRedirect);
    expect(navigations, ['/dashboard']);
  });

  testWidgets('sentuhan membatalkan pengalihan otomatis', (tester) async {
    final navigations = await _pump(tester);

    await tester.tap(find.text('Sistem siap dipakai'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(navigations, isEmpty);
  });

  testWidgets('tombol lanjut tersedia tanpa menunggu timer', (tester) async {
    final navigations = await _pump(tester);

    await tester.tap(find.text('Lanjut ke dashboard'));
    await tester.pumpAndSettle();

    expect(navigations, ['/dashboard']);
  });

  testWidgets('tidak ada tombol perangkat atau lewati', (tester) async {
    await _pump(tester);

    expect(find.text('Daftarkan perangkat ini'), findsNothing);
    expect(find.text('Lewati'), findsNothing);
  });
}