import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RejectedLogin implements DeviceService {
  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async => throw const DeviceApiException(401);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, List<DeviceEmployee> employees) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        deviceTokenProvider.overrideWith((_) async => 'stored-token'),
        deviceServiceProvider.overrideWithValue(_RejectedLogin()),
        deviceEmployeesProvider.overrideWith((ref) async {
          await ref.watch(deviceTokenProvider.future);
          return employees;
        }),
      ],
      child: const MaterialApp(home: DeviceLoginScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('PIN bawaan hanya tampil setelah memilih pemilik PIN bawaan', (
    tester,
  ) async {
    await _pump(tester, [
      DeviceEmployee.fromJson({
        'employee_id': '1',
        'name': 'Nina',
        'pin_is_default': true,
      }),
      DeviceEmployee.fromJson({
        'employee_id': '2',
        'name': 'Budi',
        'pin_is_default': false,
      }),
    ]);
    expect(find.text('PIN awal: 123456'), findsNothing);
    await tester.tap(find.text('Nina'));
    await tester.pumpAndSettle();
    expect(find.text('PIN awal: 123456'), findsOneWidget);
    await tester.tap(find.text('Pilih nama lain'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budi'));
    await tester.pumpAndSettle();
    expect(find.text('PIN awal: 123456'), findsNothing);
  });

  testWidgets('empty roster still offers email login', (tester) async {
    await _pump(tester, []);
    expect(find.text('Masuk dengan email'), findsOneWidget);
  });

  testWidgets('locked account is labelled without showing an active keypad', (
    tester,
  ) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: true),
    ]);
    expect(find.text('Terkunci'), findsOneWidget);
    await tester.tap(find.text('Nina'));
    await tester.pumpAndSettle();
    expect(find.byType(PinPad), findsNothing);
  });

  testWidgets('rejected PIN keeps the registered device and shows a retry', (
    tester,
  ) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: false),
    ]);
    await tester.tap(find.text('Nina'));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DeviceLoginScreen));
    final container = ProviderScope.containerOf(context);
    tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('123456');
    await tester.pumpAndSettle();
    expect(container.read(deviceTokenProvider).value, 'stored-token');
    expect(
      find.text('PIN atau akun tidak dapat diverifikasi.'),
      findsOneWidget,
    );
  });
}
