import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_onboarding/screens/setup_complete_screen.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Access extends StoreAccessNotifier {
  _Access(this.permissions);

  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: StoreRole.owner, permissions: permissions);
}

Future<List<String>> _pump(
  WidgetTester tester, {
  Set<String> permissions = const {},
  List<RegisteredDevice> devices = const [],
}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final navigations = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeAccessProvider.overrideWith(() => _Access(permissions)),
        registeredDevicesProvider.overrideWith((ref) async => devices),
      ],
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

  testWidgets('tombol lewati langsung berpindah dan mematikan timer', (
    tester,
  ) async {
    final navigations = await _pump(tester);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));

    expect(navigations, ['/dashboard']);
  });

  testWidgets('tombol lanjut tersedia tanpa menunggu timer', (tester) async {
    final navigations = await _pump(tester);

    await tester.tap(find.text('Lanjut ke dashboard'));
    await tester.pumpAndSettle();

    expect(navigations, ['/dashboard']);
  });

  testWidgets('tombol perangkat muncul bila belum ada perangkat terdaftar', (
    tester,
  ) async {
    final navigations = await _pump(
      tester,
      permissions: {Perm.storeSettings},
    );

    expect(find.text('Daftarkan perangkat ini'), findsOneWidget);
    await tester.tap(find.text('Daftarkan perangkat ini'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));

    expect(navigations, ['/settings/perangkat']);
  });

  testWidgets('tombol perangkat disembunyikan tanpa izin pengaturan toko', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Daftarkan perangkat ini'), findsNothing);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
  });

  testWidgets('tombol perangkat disembunyikan bila perangkat sudah ada', (
    tester,
  ) async {
    await _pump(
      tester,
      permissions: {Perm.storeSettings},
      devices: const [
        RegisteredDevice(id: 'device-1', name: 'Kasir depan'),
      ],
    );

    expect(find.text('Daftarkan perangkat ini'), findsNothing);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
  });
}