import 'dart:async';

import 'package:flutter/widgets.dart';

class SavedOrderSyncLifecycleObserver with WidgetsBindingObserver {
  SavedOrderSyncLifecycleObserver({
    required Stream<bool> connectivity,
    required Future<void> Function() onTrigger,
  }) : _connectivity = connectivity,
       _onTrigger = onTrigger;

  final Stream<bool> _connectivity;
  final Future<void> Function() _onTrigger;
  StreamSubscription<bool>? _subscription;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _subscription = _connectivity.listen((available) {
      if (available) unawaited(_onTrigger());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_started && state == AppLifecycleState.resumed) {
      unawaited(_onTrigger());
    }
  }

  void dispose() {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _subscription = null;
  }
}
