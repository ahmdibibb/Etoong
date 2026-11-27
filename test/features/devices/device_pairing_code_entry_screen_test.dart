import 'dart:async';

import 'package:etoong/config/app_router.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Devices implements DeviceService {
  final calls = <String>[];
  DeviceApiException? failure;
  Completer<void>? pending;
  bool paired = false;
  String? rosterToken;

  @override
  Future<void> pairDevice(String code) async {
    calls.add(code);
    await pending?.future;
    final error = failure;
    if (error != null) throw error;
    paired = true;
  }

  @override
  Future<DeviceRoster> fetchRoster(String token) async {
    rosterToken = token;
    return (
      storeId: 'outlet',
      employees: const [
        DeviceEmployee(
          employeeId: 'employee',
          name: 'Kasir Cabang Tujuan',
          locked: false,
        ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async =>
      const StoreAccess(role: '', permissions: {});
}

Future<void> _pump(WidgetTester tester, _Devices service) async {
  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(null),
      isOfflineProvider.overrideWithValue(false),
      storeAccessProvider.overrideWith(_Access.new),
      deviceServiceProvider.overrideWithValue(service),
      deviceTokenProvider.overrideWith(
        (_) async => service.paired ? 'paired' : null,
      ),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(routerProvider);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  router.go('/device-pair');
  await tester.pumpAndSettle();
}

FilledButton _submit(WidgetTester tester) =>
    tester.widget(find.widgetWithText(FilledButton, 'Pasang'));

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'alfabet, tempel, submit manual dan token mengarahkan ke layar PIN',
    (tester) async {
      final service = _Devices();
      await _pump(tester, service);
      await tester.enterText(find.byType(TextField), 'aO0bIL1c');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'ABC',
      );
      expect(_submit(tester).onPressed, isNull);

      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? {'text': ' abc - d e f '}
            : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.text('Tempel'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'ABCDEF',
      );
      expect(_submit(tester).onPressed, isNotNull);
      expect(service.calls, isEmpty);
      await tester.tap(find.text('Pasang'));
      await tester.pumpAndSettle();
      expect(service.calls, ['ABCDEF']);
      expect(find.text('Pilih Karyawan'), findsOneWidget);
      expect(service.rosterToken, 'paired');
      await tester.tap(find.text('Pilih Karyawan'));
      await tester.pumpAndSettle();
      expect(find.text('Kasir Cabang Tujuan'), findsOneWidget);
    },
  );

  testWidgets('pemasangan yang berjalan menolak ketukan kedua', (tester) async {
    final service = _Devices()
      ..pending = Completer<void>()
      ..failure = const DevicePairingException(400);
    await _pump(tester, service);
    await tester.enterText(find.byType(TextField), 'abcdef');
    await tester.pump();
    await tester.tap(find.text('Pasang'));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Memasang…'))
          .onPressed,
      isNull,
    );
    service.pending!.complete();
    await tester.pumpAndSettle();
    expect(service.calls, ['ABCDEF']);
    expect(
      find.text('Kode pasang tidak valid atau sudah tidak berlaku.'),
      findsOneWidget,
    );
    expect(_submit(tester).onPressed, isNotNull);
  });

  testWidgets('429 menahan tombol sesuai retry_after meski kode diedit', (
    tester,
  ) async {
    final service = _Devices()
      ..failure = const DeviceApiException(429, retryAfter: 61);
    await _pump(tester, service);
    await tester.enterText(find.byType(TextField), 'abcdef');
    await tester.pump();
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    expect(
      find.text('Terlalu banyak percobaan. Coba lagi dalam 2 menit.'),
      findsOneWidget,
    );
    expect(_submit(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'abc-def');
    await tester.pump(const Duration(seconds: 60));
    expect(_submit(tester).onPressed, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(_submit(tester).onPressed, isNotNull);
    expect(service.calls, ['ABCDEF']);
  });
}
