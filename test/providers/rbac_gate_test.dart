import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Notifier yang bisa dikendalikan test: `pending` meniru cold start, lalu
/// test memancarkan state berikutnya persis seperti `refresh()` produksi.
class _TestAccessNotifier extends StoreAccessNotifier {
  _TestAccessNotifier({this.permissions = const {}, this.pending = false});

  final Set<String> permissions;
  final bool pending;

  @override
  Future<StoreAccess> build() {
    if (pending) return Completer<StoreAccess>().future;
    return Future.value(
      StoreAccess(role: StoreRole.cashier, permissions: permissions),
    );
  }

  /// Sama dengan langkah pertama `StoreAccessNotifier.refresh()`.
  void startRefresh() => state = const AsyncValue.loading();

  /// Sama dengan hasil `AsyncValue.guard` ketika fetch gagal.
  void failRefresh() => state = AsyncValue.error(
    Exception('permission unavailable'),
    StackTrace.empty,
  );
}

ProviderContainer _container(_TestAccessNotifier notifier) {
  final container = ProviderContainer(
    overrides: [storeAccessProvider.overrideWith(() => notifier)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('canProvider menolak saat izin belum diketahui atau gagal', () {
    test('cold start (belum ada nilai) menolak', () {
      final container = _container(
        _TestAccessNotifier(pending: true, permissions: {Perm.posDiscount}),
      );

      expect(container.read(canProvider(Perm.posDiscount)), isFalse);
    });

    test(
      'refresh berjalan mempertahankan izin terakhir yang diketahui',
      () async {
        final notifier = _TestAccessNotifier(permissions: {Perm.posDiscount});
        final container = _container(notifier);
        await container.read(storeAccessProvider.future);

        notifier.startRefresh();

        // Layar tidak dikunci saat polling: isian formulir tetap hidup.
        expect(container.read(storeAccessProvider).isLoading, isTrue);
        expect(container.read(canProvider(Perm.posDiscount)), isTrue);
      },
    );

    test('refresh gagal tidak memakai izin lama', () async {
      final notifier = _TestAccessNotifier(permissions: {Perm.posDiscount});
      final container = _container(notifier);
      await container.read(storeAccessProvider.future);

      notifier.failRefresh();

      expect(container.read(storeAccessProvider).hasValue, isTrue);
      expect(container.read(canProvider(Perm.posDiscount)), isFalse);
    });
  });

  group('currentRoleProvider ikut fail-closed', () {
    test('refresh gagal mengosongkan peran', () async {
      final notifier = _TestAccessNotifier(permissions: {Perm.staffManage});
      final container = _container(notifier);
      await container.read(storeAccessProvider.future);
      expect(container.read(currentRoleProvider), StoreRole.cashier);

      notifier.failRefresh();

      expect(container.read(currentRoleProvider), isEmpty);
    });
  });

  group('canWidget mengikuti aturan yang sama dengan canProvider', () {
    Future<void> pumpWidgetWith(
      WidgetTester tester,
      _TestAccessNotifier notifier,
      void Function(bool value) onRead,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeAccessProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                onRead(canWidget(ref, Perm.posDiscount));
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('cold start menolak', (tester) async {
      bool? result;
      await pumpWidgetWith(
        tester,
        _TestAccessNotifier(pending: true, permissions: {Perm.posDiscount}),
        (value) => result = value,
      );

      expect(result, isFalse);
    });

    testWidgets('refresh gagal menolak walau nilai lama tertahan', (
      tester,
    ) async {
      final notifier = _TestAccessNotifier(permissions: {Perm.posDiscount});
      bool? result;
      await pumpWidgetWith(tester, notifier, (value) => result = value);
      expect(result, isTrue);

      notifier.failRefresh();
      await tester.pump();

      expect(result, isFalse);
    });
  });

  group('PermissionGate menolak saat izin belum diketahui atau gagal', () {
    Future<void> pumpGate(
      WidgetTester tester,
      _TestAccessNotifier notifier,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeAccessProvider.overrideWith(() => notifier)],
          child: const MaterialApp(
            home: PermissionGate(
              permission: Perm.posDiscount,
              lockedFallback: Text('terkunci'),
              child: Text('terbuka'),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('cold start menampilkan fallback terkunci', (tester) async {
      await pumpGate(
        tester,
        _TestAccessNotifier(pending: true, permissions: {Perm.posDiscount}),
      );

      expect(find.text('terkunci'), findsOneWidget);
      expect(find.text('terbuka'), findsNothing);
    });

    testWidgets('refresh gagal menampilkan fallback terkunci', (tester) async {
      final notifier = _TestAccessNotifier(permissions: {Perm.posDiscount});
      await pumpGate(tester, notifier);
      expect(find.text('terbuka'), findsOneWidget);

      notifier.failRefresh();
      await tester.pump();

      expect(find.text('terkunci'), findsOneWidget);
      expect(find.text('terbuka'), findsNothing);
    });

    testWidgets('izin tersedia membuka gate', (tester) async {
      await pumpGate(
        tester,
        _TestAccessNotifier(permissions: {Perm.posDiscount}),
      );

      expect(find.text('terbuka'), findsOneWidget);
      expect(find.text('terkunci'), findsNothing);
    });
  });
}
