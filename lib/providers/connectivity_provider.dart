import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Status konektivitas perangkat. Selama belum diketahui, dianggap online
/// supaya kontrol tidak terkunci karena status yang belum terbaca.
final connectivityProvider = StreamProvider<List<ConnectivityResult>>((
  ref,
) async* {
  final connectivity = Connectivity();
  yield await connectivity.checkConnectivity();
  yield* connectivity.onConnectivityChanged;
});

final isOfflineProvider = Provider<bool>((ref) {
  final results = ref.watch(connectivityProvider).value;
  if (results == null || results.isEmpty) return false;
  return results.every((result) => result == ConnectivityResult.none);
});
