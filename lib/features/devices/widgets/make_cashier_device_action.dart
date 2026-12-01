import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/permissions.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../employees/models/team_member.dart';
import '../../employees/providers/team_providers.dart';
import '../providers/device_connect_provider.dart';

/// Apakah ada minimal satu karyawan non-Pemilik yang aktif dan punya akun PIN.
bool hasEligibleOutletEmployee(List<TeamMember> members) => members.any(
  (m) => m.isActive && m.role != StoreRole.owner && m.hasAccount,
);

/// Dialog pemberitahuan bahwa cabang belum memiliki karyawan aktif ber-PIN.
Future<bool> showNoEligibleEmployeeDialog(BuildContext context) async {
  final goTeam = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Belum ada karyawan'),
      content: const Text(
        'Tambahkan minimal satu karyawan aktif selain Pemilik '
        '(Manajer, Kasir, atau Gudang) agar perangkat kasir bisa dipakai masuk.',
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Tambah karyawan'),
        ),
      ],
    ),
  );
  return goTeam == true;
}

/// Memulai alur eksplisit "Jadikan perangkat ini kasir outlet" (K44/R1.b).
///
/// Memastikan ada koneksi internet dan minimal satu karyawan non-Pemilik
/// (jalan cepat bila hanya satu cabang) sebelum mengarahkan Pemilik ke `/device-connect`.
Future<void> startMakeCashierDeviceFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  if (ref.read(isOfflineProvider)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Sambungkan internet untuk menjadikan perangkat ini kasir outlet.',
        ),
      ),
    );
    return;
  }

  var activeBranchCount = 1;
  try {
    final branches = await ref.read(branchesProvider.future);
    activeBranchCount = branches.where((b) => b.isActive).length;
  } catch (_) {
    activeBranchCount = 1;
  }
  if (!context.mounted) return;

  if (activeBranchCount <= 1) {
    List<TeamMember> team;
    try {
      team = await ref.read(teamListProvider.future);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessage(error))));
      return;
    }
    if (!context.mounted) return;

    if (!hasEligibleOutletEmployee(team)) {
      final goTeam = await showNoEligibleEmployeeDialog(context);
      if (goTeam && context.mounted) {
        GoRouter.maybeOf(context)?.push('/settings/karyawan');
      }
      return;
    }
  }

  ref
      .read(deviceConnectProvider.notifier)
      .start(setup: false, requirePassword: true);
  GoRouter.maybeOf(context)?.go('/device-connect');
}
