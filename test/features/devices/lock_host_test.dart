import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LockSettings extends SettingsNotifier {
  _LockSettings(this.minutes);

  final int minutes;

  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(autoLockMinutes: minutes);
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  int minutes, {
  bool offline = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      isOfflineProvider.overrideWithValue(offline),
      profileProvider.overrideWith((_) async => null as Profile?),
      settingsProvider.overrideWith(() => _LockSettings(minutes)),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: LockHost(
          child: Scaffold(body: Center(child: Text('Keranjang'))),
        ),
      ),
    ),
  );
  return container;
}

void main() {
  for (final minutes in [1, 5, 15]) {
    testWidgets('locks after $minutes minutes and preserves the screen', (
      tester,
    ) async {
      final container = await _pump(tester, minutes);
      final idle = Duration(minutes: minutes);
      await tester.pump(idle - const Duration(seconds: 1));
      expect(container.read(lockProvider), isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(lockProvider), isTrue);
      expect(find.text('Keranjang'), findsNothing);
      expect(find.text('Keranjang', skipOffstage: false), findsOneWidget);
      container.read(lockProvider.notifier).unlock();
      await tester.pump();
      expect(find.text('Keranjang'), findsOneWidget);
    });
  }

  testWidgets('pointer input restarts the idle countdown', (tester) async {
    final container = await _pump(tester, 1);
    await tester.pump(const Duration(seconds: 45));
    await tester.tap(find.text('Keranjang'));
    await tester.pump(const Duration(seconds: 30));
    expect(container.read(lockProvider), isFalse);
    await tester.pump(const Duration(seconds: 30));
    expect(container.read(lockProvider), isTrue);
  });

  testWidgets('disabled timeout still permits manual lock', (tester) async {
    final container = await _pump(tester, 0);
    await tester.pump(const Duration(hours: 1));
    expect(container.read(lockProvider), isFalse);
    container.read(lockProvider.notifier).lock();
    await tester.pump();
    expect(find.text('Keranjang'), findsNothing);
  });

  testWidgets(
    'a new account does not inherit the previous account screen lock',
    (tester) async {
      final container = await _pump(tester, 0);
      container.read(lockProvider.notifier).lock();
      await tester.pump();
      expect(find.text('Keranjang'), findsNothing);
      container.read(authEpochProvider.notifier).bump();
      await tester.pump();
      expect(find.text('Keranjang'), findsOneWidget);
    },
  );

  testWidgets('offline does not start an idle lock', (tester) async {
    final container = await _pump(tester, 1, offline: true);
    await tester.pump(const Duration(minutes: 2));
    expect(container.read(lockProvider), isFalse);
  });

  testWidgets('returning from background starts a fresh countdown', (
    tester,
  ) async {
    final container = await _pump(tester, 1);
    await tester.pump(const Duration(seconds: 45));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 2));
    expect(container.read(lockProvider), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 59));
    expect(container.read(lockProvider), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(lockProvider), isTrue);
  });
}
