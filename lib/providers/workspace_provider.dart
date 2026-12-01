import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/devices/providers/device_providers.dart';
import 'auth_provider.dart';
import 'rbac_provider.dart';

/// Ruang kerja Pemilik di HP Pemilik (tanpa token perangkat):
/// - [pusat]: Ringkasan Usaha lintas outlet (/business).
/// - [outlet]: Ruang kerja satu outlet aktif (/dashboard dan operasional).
enum OwnerWorkspace { pusat, outlet }

class WorkspaceNotifier extends Notifier<OwnerWorkspace> {
  @override
  OwnerWorkspace build() {
    // Reset kembali ke pusat saat akun berganti atau keluar; tidak
    // menonton authEpochProvider karena switchBranch menaikkan authEpoch.
    ref.watch(currentUserIdProvider);
    return OwnerWorkspace.pusat;
  }

  void enterOutlet() => state = OwnerWorkspace.outlet;

  void enterPusat() => state = OwnerWorkspace.pusat;
}

final workspaceProvider = NotifierProvider<WorkspaceNotifier, OwnerWorkspace>(
  WorkspaceNotifier.new,
);

/// Ruang kerja efektif yang dipakai UI (Header, Drawer, Settings, Laporan).
///
/// Hanya Pemilik tanpa token perangkat (HP Pemilik) yang bisa berada di ruang
/// kerja [OwnerWorkspace.pusat]. Peran lain dan perangkat bertoken selalu
/// berada di [OwnerWorkspace.outlet].
final effectiveWorkspaceProvider = Provider<OwnerWorkspace>((ref) {
  final access = ref.watch(storeAccessProvider);
  final role = access.hasError ? '' : (access.value?.role ?? '');
  final token = ref.watch(deviceTokenProvider);
  final cashierMode =
      token.isLoading || token.hasError ? null : token.requireValue != null;
  if (!isOwnerRole(role) || cashierMode == true) {
    return OwnerWorkspace.outlet;
  }
  return ref.watch(workspaceProvider);
});
