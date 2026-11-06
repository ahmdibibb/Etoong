import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/services/saved_order_sync_lifecycle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('resume dan reconnect memicu drain tanpa trigger saat offline', () async {
    final connectivity = StreamController<bool>();
    addTearDown(connectivity.close);
    var triggers = 0;
    final lifecycle = SavedOrderSyncLifecycleObserver(
      connectivity: connectivity.stream,
      onTrigger: () async => triggers++,
    );
    addTearDown(lifecycle.dispose);
    lifecycle.start();

    connectivity.add(false);
    await Future<void>.delayed(Duration.zero);
    expect(triggers, 0);

    connectivity.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(triggers, 1);

    lifecycle.didChangeAppLifecycleState(AppLifecycleState.paused);
    await Future<void>.delayed(Duration.zero);
    expect(triggers, 1);

    lifecycle.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(triggers, 2);
  });

  test('dispose menghentikan reconnect trigger', () async {
    final connectivity = StreamController<bool>();
    addTearDown(connectivity.close);
    var triggers = 0;
    final lifecycle = SavedOrderSyncLifecycleObserver(
      connectivity: connectivity.stream,
      onTrigger: () async => triggers++,
    );
    lifecycle.start();
    lifecycle.dispose();

    connectivity.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(triggers, 0);
  });
}
