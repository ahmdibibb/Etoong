import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';

/// Status gembok layar. Keranjang dan state lain tetap di provider masing-masing.
class LockNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authEpochProvider);
    return false;
  }

  void lock() => state = true;

  void unlock() => state = false;
}

final lockProvider = NotifierProvider<LockNotifier, bool>(LockNotifier.new);
