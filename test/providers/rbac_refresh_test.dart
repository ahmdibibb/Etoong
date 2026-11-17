import 'dart:async';

import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeRefreshScheduler {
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

void main() {
  testWidgets('refresh coordinator schedules a 60 second foreground tick', (
    tester,
  ) async {
    final scheduler = FakeRefreshScheduler();
    final coordinator = PermissionRefreshCoordinator(
      refresh: () async {},
      scheduler: scheduler.schedule,
    );
    addTearDown(coordinator.dispose);

    expect(scheduler.duration, const Duration(seconds: 60));
  });

  testWidgets('periodic refresh does not overlap an active request', (
    tester,
  ) async {
    final scheduler = FakeRefreshScheduler();
    final firstRefresh = Completer<void>();
    var refreshCount = 0;
    final coordinator = PermissionRefreshCoordinator(
      refresh: () {
        refreshCount++;
        return firstRefresh.future;
      },
      scheduler: scheduler.schedule,
    );
    addTearDown(coordinator.dispose);

    scheduler.tick();
    scheduler.tick();
    await tester.pump();
    expect(refreshCount, 1);

    firstRefresh.complete();
    await tester.pump();
    scheduler.tick();
    await tester.pump();
    expect(refreshCount, 2);
  });

  testWidgets('background stops polling and resume refreshes immediately', (
    tester,
  ) async {
    final scheduler = FakeRefreshScheduler();
    var refreshCount = 0;
    final coordinator = PermissionRefreshCoordinator(
      refresh: () async {
        refreshCount++;
      },
      scheduler: scheduler.schedule,
    );
    addTearDown(coordinator.dispose);

    coordinator.handleLifecycleChange(AppLifecycleState.paused);
    expect(scheduler.cancelCount, 1);
    expect(scheduler.callback, isNull);

    coordinator.handleLifecycleChange(AppLifecycleState.resumed);
    await tester.pump();
    expect(refreshCount, 1);
    expect(scheduler.duration, const Duration(seconds: 60));
    expect(scheduler.callback, isNotNull);
  });

  testWidgets('dispose cancels the active timer', (tester) async {
    final scheduler = FakeRefreshScheduler();
    final coordinator = PermissionRefreshCoordinator(
      refresh: () async {},
      scheduler: scheduler.schedule,
    );

    coordinator.dispose();

    expect(scheduler.cancelCount, 1);
  });
}
