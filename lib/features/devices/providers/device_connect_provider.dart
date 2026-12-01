import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Penanda sambung perangkat selama satu sesi email.
///
/// Sengaja hanya di memori: menutup aplikasi membatalkan undangan tanpa
/// meninggalkan jejak, dan Owner dapat menyambung nanti di Pengaturan.
class DeviceConnectState {
  const DeviceConnectState({
    this.pending = false,
    this.branchChosen = false,
    this.setup = false,
    this.requirePassword = false,
  });

  final bool pending;
  final bool branchChosen;

  /// `true` bila dimulai dari persiapan sistem, bukan dari Masuk.
  final bool setup;

  /// `true` bila dipicu dari aksi eksplisit "Jadikan perangkat ini kasir outlet".
  final bool requirePassword;
}

class DeviceConnectNotifier extends Notifier<DeviceConnectState> {
  @override
  DeviceConnectState build() => const DeviceConnectState();

  void start({required bool setup, bool requirePassword = false}) =>
      state = DeviceConnectState(
        pending: true,
        setup: setup,
        requirePassword: requirePassword,
      );

  void markBranchChosen() => state = DeviceConnectState(
    pending: state.pending,
    branchChosen: true,
    setup: state.setup,
    requirePassword: state.requirePassword,
  );

  void clear() => state = const DeviceConnectState();
}

final deviceConnectProvider =
    NotifierProvider<DeviceConnectNotifier, DeviceConnectState>(
      DeviceConnectNotifier.new,
    );