import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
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

class _ExitAudit extends ActivityLogRepository {
  final request = Completer<void>();
  int calls = 0;

  @override
  Future<void> logCashierExit() {
    calls++;
    return request.future;
  }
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
  for (final scenario in ['gagal', 'habis waktu', 'offline']) {
    testWidgets('Keluar Kasir tetap sign out jika log $scenario', (
      tester,
    ) async {
      final auth = _Auth();
      final audit = _ExitAudit();
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authNotifierProvider.overrideWith(() => auth),
            currentUserIdProvider.overrideWithValue('aktif'),
            deviceTokenProvider.overrideWith((_) async => 'perangkat'),
            isOfflineProvider.overrideWithValue(scenario == 'offline'),
            activityLogRepositoryProvider.overrideWithValue(audit),
            cashRegisterStatusProvider.overrideWithValue(
              const CashRegisterStatus(CashRegisterMode.closed),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: visible,
                builder: (context, visible, _) {
                  if (!visible) return const SizedBox.shrink();
                  return Consumer(
                    builder: (context, ref, _) {
                      ref.watch(deviceTokenProvider);
                      return TextButton(
                        onPressed: () => leaveCashier(context, ref),
                        child: const Text('Mulai keluar'),
                      );
                    },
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
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(audit.calls, scenario == 'offline' ? 0 : 1);
      if (scenario != 'offline') {
        expect(auth.exits, 0);
        if (scenario == 'gagal') {
          visible.value = false;
          await tester.pump();
          audit.request.completeError(StateError('Server tidak tersedia'));
        }
        await tester.pump(const Duration(seconds: 3));
      }
      expect(auth.exits, 1);
    });
  }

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
