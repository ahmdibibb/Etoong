import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../models/pin_models.dart';
import '../repositories/pin_repository.dart';

final pinRepositoryProvider = Provider<PinRepository>((ref) => PinRepository());

/// Status PIN akun aktif. Diinvalidasi setelah membuat, mengganti, atau
/// memulihkan PIN.
final myPinStatusProvider = FutureProvider<MyPinStatus>((ref) async {
  ref.watch(authEpochProvider);
  return ref.read(pinRepositoryProvider).getStatus();
});
