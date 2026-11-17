import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/widgets/permission_refresh_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingScheduler {
  Duration? duration;
  VoidCallback? callback;
  int cancelCount = 0;

  CancelRefreshTimer schedule(Duration interval, VoidCallback onTick) {
    duration = interval;
    callback = onTick;
    return () {
      cancelCount++;
      callback = null;
    };
  }

  void tick() => callback?.call();
}

class _CountingAccessNotifier extends StoreAccessNotifier {
  int refreshCalls = 0;

  @override
  Future<StoreAccess> build() async =>
      const StoreAccess(role: StoreRole.owner, permissions: {Perm.posSell});

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

void main() {
  testWidgets('host memegang polling 60 detik di atas router', (tester) async {
    final scheduler = _RecordingScheduler();
    final access = _CountingAccessNotifier();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeAccessProvider.overrideWith(() => access),
          permissionRefreshSchedulerProvider.overrideWithValue(
            scheduler.schedule,
          ),
        ],
        child: const PermissionRefreshHost(
          child: MaterialApp(home: Scaffold(body: Text('layar'))),
        ),
      ),
    );
    await tester.pump();

    expect(scheduler.duration, const Duration(seconds: 60));
    scheduler.tick();
    await tester.pump();
    expect(access.refreshCalls, 1);
  });

  testWidgets('host melepas timer saat widget dibuang', (tester) async {
    final scheduler = _RecordingScheduler();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeAccessProvider.overrideWith(_CountingAccessNotifier.new),
          permissionRefreshSchedulerProvider.overrideWithValue(
            scheduler.schedule,
          ),
        ],
        child: const PermissionRefreshHost(
          child: MaterialApp(home: Scaffold(body: Text('layar'))),
        ),
      ),
    );
    await tester.pump();
    expect(scheduler.callback, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(scheduler.cancelCount, 1);
    expect(scheduler.callback, isNull);
  });

  testWidgets('host merespons resume aplikasi dengan refresh segera', (
    tester,
  ) async {
    final scheduler = _RecordingScheduler();
    final access = _CountingAccessNotifier();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeAccessProvider.overrideWith(() => access),
          permissionRefreshSchedulerProvider.overrideWithValue(
            scheduler.schedule,
          ),
        ],
        child: const PermissionRefreshHost(
          child: MaterialApp(home: Scaffold(body: Text('layar'))),
        ),
      ),
    );
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(access.refreshCalls, 1);
    expect(scheduler.callback, isNotNull);
  });
}
