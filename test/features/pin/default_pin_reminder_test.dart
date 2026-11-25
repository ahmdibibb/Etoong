import 'dart:async';
import 'dart:convert';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/widgets/default_pin_reminder.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _message = 'PIN Anda masih 123456. Ganti sekarang?';

class _PinRepository implements PinRepository {
  bool isDefault = true;

  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async =>
      const PinCheckResult(ok: true);

  @override
  Future<PinCheckResult> changePin(String oldPin, String newPin) async {
    isDefault = false;
    return const PinCheckResult(ok: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Session _session(String id, int time) {
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode({
            'session_id': id,
            'iat': time,
            'amr': [
              {'method': 'password', 'timestamp': time},
            ],
          }),
        ),
      )
      .replaceAll('=', '');
  return Session(
    accessToken: 'header.$payload.signature',
    tokenType: 'bearer',
    user: User(
      id: 'user',
      appMetadata: {},
      userMetadata: null,
      aud: '',
      createdAt: '',
    ),
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('status membaca is_default dengan nilai cadangan false', () {
    expect(MyPinStatus.fromJson({'is_default': true}).isDefault, isTrue);
    expect(MyPinStatus.fromJson({}).isDefault, isFalse);
  });

  for (final mustChange in [false, true]) {
    testWidgets('pengingat sesi baru, mustChange=$mustChange', (tester) async {
      final auth = StreamController<AuthState>();
      addTearDown(auth.close);
      final navigator = GlobalKey<NavigatorState>();
      final repository = _PinRepository();
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((_) => auth.stream),
          appAccessProvider.overrideWith((_) async => AppAccessState.ready),
          myPinStatusProvider.overrideWith(
            (_) async => MyPinStatus.fromJson({
              'has_pin': true,
              'is_default': repository.isDefault,
              'must_change': mustChange,
            }),
          ),
          pinRepositoryProvider.overrideWithValue(repository),
          currentUserIdProvider.overrideWithValue('user'),
        ],
      );
      addTearDown(container.dispose);
      await container.read(myPinStatusProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: navigator,
            builder: (_, child) =>
                DefaultPinReminder(navigatorKey: navigator, child: child!),
            home: const Scaffold(body: Text('Kasir')),
          ),
        ),
      );
      final first = _session('first', 100);
      auth.add(AuthState(AuthChangeEvent.initialSession, first));
      await tester.pumpAndSettle();
      expect(find.text(_message), findsNothing);
      auth.add(AuthState(AuthChangeEvent.signedOut, null));
      await tester.pumpAndSettle();
      // Masuk perangkat memasang sesi dengan refresh token dari Edge Function.
      auth.add(
        AuthState(AuthChangeEvent.tokenRefreshed, _session('second', 101)),
      );
      await tester.pumpAndSettle();
      if (mustChange) {
        expect(find.text(_message), findsNothing);
        return;
      }
      expect(find.text(_message), findsOneWidget);
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();

      final lock = container.read(lockProvider.notifier);
      lock.lock();
      await tester.pump();
      lock.unlock();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Pengaturan')),
        ),
      );
      auth.add(
        AuthState(AuthChangeEvent.tokenRefreshed, _session('second', 102)),
      );
      auth.add(AuthState(AuthChangeEvent.signedIn, _session('second', 102)));
      await tester.pumpAndSettle();
      expect(find.text(_message), findsNothing);

      auth.add(AuthState(AuthChangeEvent.signedOut, null));
      await tester.pumpAndSettle();
      auth.add(AuthState(AuthChangeEvent.signedIn, _session('second', 102)));
      await tester.pumpAndSettle();
      expect(find.text(_message), findsNothing);

      auth.add(AuthState(AuthChangeEvent.signedIn, _session('third', 103)));
      await tester.pumpAndSettle();
      expect(find.text(_message), findsOneWidget);
      await tester.tap(find.text('Ganti'));
      await tester.pumpAndSettle();
      expect(find.text('PIN Lama'), findsOneWidget);
      expect(find.byType(PinPad), findsOneWidget);
      for (final pin in ['123456', '864209', '864209']) {
        tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted(pin);
        await tester.pumpAndSettle();
      }
      expect(find.byType(PinPad), findsNothing);
      expect(
        (await container.read(myPinStatusProvider.future)).isDefault,
        isFalse,
      );
    });
  }
}
