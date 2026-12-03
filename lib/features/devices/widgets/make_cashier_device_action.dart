import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/permissions.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../employees/models/team_member.dart';
import '../models/device_models.dart';
import 'make_cashier_device_dialog.dart';

/// Apakah ada minimal satu karyawan non-Pemilik yang aktif dan punya akun PIN.
///
/// Bila [storeId] diberikan dan anggota punya daftar `branchIds`, hanya
/// dihitung bila anggota terdaftar pada cabang tersebut.
bool hasEligibleOutletEmployee(List<TeamMember> members, {String? storeId}) =>
    members.any((m) {
      if (!m.isActive || m.role == StoreRole.owner || !m.hasAccount) {
        return false;
      }
      if (storeId == null || storeId.isEmpty || m.branchIds.isEmpty) {
        return true;
      }
      return m.branchIds.contains(storeId) || m.homeStoreId == storeId;
    });

/// Memetakan error pendaftaran perangkat menjadi kebutuhan kata sandi & pesan pengguna.
({bool needsPassword, String message}) mapDeviceConnectError(Object error) {
  final code = error is PostgrestException ? error.code : errorCode(error);
  final message = error is PostgrestException ? error.message : '';
  if (code == '42501' && message.contains('Masuk ulang dengan kata sandi')) {
    return (
      needsPassword: true,
      message: 'Masuk ulang dengan kata sandi untuk perangkat ini.',
    );
  }
  if (code == '53400') {
    return (
      needsPassword: false,
      message: DeviceApiException(
        429,
        retryAfter: int.tryParse(
          '${error is PostgrestException ? error.details : ''}',
        ),
      ).message,
    );
  }
  if (isNetworkError(error)) {
    return (
      needsPassword: false,
      message: 'Sambungkan internet untuk menghubungkan perangkat ini.',
    );
  }
  return (needsPassword: false, message: userMessage(error));
}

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

/// Membuka popup dialog "Jadikan perangkat ini kasir outlet" (T5).
///
/// Seluruh langkah (pemilihan outlet, cek karyawan C2, kata sandi Pemilik,
/// loading, serta pesan error & coba lagi) berjalan di dalam satu dialog tengah
/// tanpa meninggalkan rute saat ini.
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

  await showDialog<void>(
    context: context,
    builder: (_) => const MakeCashierDeviceDialog(),
  );
}
