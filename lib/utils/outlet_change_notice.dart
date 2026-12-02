import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/devices/providers/device_providers.dart';
import '../providers/branch_provider.dart';
import '../providers/rbac_provider.dart';
import '../providers/workspace_provider.dart';

/// Apakah sesi aktif adalah Pemilik yang sedang masuk ke ruang kerja outlet.
bool isOwnerOutletSession(WidgetRef ref) {
  final role = ref.read(currentRoleProvider);
  final cashierMode = ref.read(cashierModeProvider);
  if (!isOwnerRole(role) || cashierMode == true) return false;
  try {
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.read(workspaceProvider),
    );
    return workspace == OwnerWorkspace.outlet;
  } catch (_) {
    // Uji widget terisolasi dapat memompa form tanpa inisialisasi Supabase/workspaceProvider.
    return false;
  }
}

/// Menentukan pesan pemberitahuan perubahan master data / pengaturan di outlet.
///
/// Mengembalikan pesan khusus Pemilik di ruang kerja outlet, atau
/// [fallbackMessage] bagi peran lain maupun Pemilik di pusat.
String? resolveOutletChangeMessage(
  WidgetRef ref,
  String objectLabel, {
  String? fallbackMessage,
}) {
  if (!isOwnerOutletSession(ref)) return fallbackMessage;
  String branchName;
  try {
    branchName = ref.read(activeBranchNameProvider).trim();
  } catch (_) {
    branchName = '';
  }
  if (branchName.isNotEmpty) {
    return 'Anda baru saja mengubah $objectLabel di outlet $branchName.';
  }
  return 'Anda baru saja mengubah $objectLabel di outlet ini.';
}

/// Pintu tunggal snackbar pemberitahuan perubahan data master / pengaturan di outlet (U4).
void showOutletChangeNotice(
  BuildContext context,
  WidgetRef ref,
  String objectLabel, {
  String? fallbackMessage,
  Color? backgroundColor,
  SnackBarBehavior? behavior,
  ShapeBorder? shape,
  Widget Function(String message)? contentBuilder,
  ScaffoldMessengerState? messenger,
}) {
  final isOwnerOutlet = isOwnerOutletSession(ref);
  final message = resolveOutletChangeMessage(
    ref,
    objectLabel,
    fallbackMessage: fallbackMessage,
  );
  if (message == null || message.isEmpty) return;

  final targetMessenger = messenger ?? ScaffoldMessenger.maybeOf(context);
  targetMessenger?.showSnackBar(
    SnackBar(
      content: !isOwnerOutlet && contentBuilder != null
          ? contentBuilder(message)
          : Text(message),
      backgroundColor: backgroundColor,
      behavior: behavior,
      shape: shape,
    ),
  );
}
