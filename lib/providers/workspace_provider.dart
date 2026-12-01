import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/devices/providers/device_providers.dart';
import 'auth_provider.dart';
import 'rbac_provider.dart';

/// Ruang kerja Pemilik di HP Pemilik (tanpa token perangkat):
/// - [pusat]: Ringkasan Usaha lintas outlet (/business).
/// - [outlet]: Ruang kerja satu outlet aktif (/dashboard dan operasional).
enum OwnerWorkspace { pusat, outlet }

class WorkspaceNotifier extends Notifier<OwnerWorkspace> {
  WorkspaceNotifier([this._initial = OwnerWorkspace.pusat]);

  final OwnerWorkspace _initial;

  @override
  OwnerWorkspace build() {
    // Reset kembali ke pusat saat akun berganti atau keluar; tidak
    // menonton authEpochProvider karena switchBranch menaikkan authEpoch.
    ref.watch(currentUserIdProvider);
    return _initial;
  }

  void enterOutlet() => state = OwnerWorkspace.outlet;

  void enterPusat() => state = OwnerWorkspace.pusat;
}

final workspaceProvider = NotifierProvider<WorkspaceNotifier, OwnerWorkspace>(
  WorkspaceNotifier.new,
);

/// Menghitung ruang kerja efektif tanpa menambah rantai `Provider -> Provider`
/// ke [currentRoleProvider] / [cashierModeProvider] (mencegah invalidasi
/// berantai di tengah fase build Riverpod 3). Parameter [readWorkspace] hanya
/// dipanggil bila peran adalah Pemilik di luar mode kasir, sehingga jalur lain
/// tidak ikut membaca `currentUserIdProvider` (Supabase) saat uji unit terisolasi.
OwnerWorkspace resolveEffectiveWorkspace({
  required String role,
  required bool? cashierMode,
  required OwnerWorkspace Function() readWorkspace,
}) {
  if (!isOwnerRole(role) || cashierMode == true) {
    return OwnerWorkspace.outlet;
  }
  return readWorkspace();
}

/// Ruang kerja efektif untuk pemanggil tunggal yang tidak sudah menonton
/// [currentRoleProvider] secara langsung.
final effectiveWorkspaceProvider = Provider<OwnerWorkspace>(
  (ref) => resolveEffectiveWorkspace(
    role: ref.watch(currentRoleProvider),
    cashierMode: ref.watch(cashierModeProvider),
    readWorkspace: () => ref.watch(workspaceProvider),
  ),
);
