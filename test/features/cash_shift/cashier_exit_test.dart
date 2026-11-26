import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/widgets/cash_register_actions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends AuthNotifier {
  int exits = 0;

  @override
  Future<void> signOut() async => exits++;
}

final _shift = CashShift(
  id: 'laci-terbuka',
  storeId: 'cabang',
  shiftNumber: 'SH-01',
  status: 'open',
  openingCash: 0,
  openedBy: 'aktif',
  openedAt: DateTime(2026, 11, 26, 8),
);

void main() {
  for (final offline in [false, true]) {
    testWidgets('Keluar Kasir dengan laci sendiri, offline=$offline', (
      tester,
    ) async {
      final auth = _Auth();
      final container = ProviderContainer(
        overrides: [
          authNotifierProvider.overrideWith(() => auth),
          currentUserIdProvider.overrideWithValue('aktif'),
          deviceTokenProvider.overrideWith((_) async => 'perangkat'),
          isOfflineProvider.overrideWithValue(offline),
          canProvider(Perm.shiftClose).overrideWithValue(true),
          cashRegisterStatusProvider.overrideWithValue(
            CashRegisterStatus(CashRegisterMode.open, shift: _shift),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(deviceTokenProvider);
                  return TextButton(
                    onPressed: () => leaveCashier(context, ref),
                    child: const Text('Mulai keluar'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mulai keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Keluar'), findsNothing);
      expect(find.text('Batal'), findsOneWidget);
      if (offline) {
        expect(find.text('Tutup Kasir'), findsNothing);
        await tester.tap(find.text('Kunci layar'));
        await tester.pumpAndSettle();
        expect(container.read(lockProvider), isTrue);
      } else {
        expect(find.text('Tutup Kasir'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
      }
      expect(auth.exits, 0);
    });
  }
}
