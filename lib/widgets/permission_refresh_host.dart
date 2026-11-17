import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/rbac_provider.dart';

/// Pemilik siklus refresh izin untuk seluruh aplikasi.
///
/// Coordinator sengaja dipasang di atas `MaterialApp.router` (bukan di dalam
/// `MainShell`) supaya polling 60 detik dan refresh saat resume tetap hidup pada
/// rute yang berada di luar `ShellRoute` — `/cart`, `/products/create|edit`,
/// `/purchasing/*`, `/rekap-kas/*`, `/absensi/*`, `/stock-opname/:id`,
/// `/all-transactions`, dan `/settings/tax|receipt`.
class PermissionRefreshHost extends ConsumerStatefulWidget {
  const PermissionRefreshHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PermissionRefreshHost> createState() =>
      _PermissionRefreshHostState();
}

class _PermissionRefreshHostState extends ConsumerState<PermissionRefreshHost> {
  late final PermissionRefreshCoordinator _coordinator;

  @override
  void initState() {
    super.initState();
    _coordinator = PermissionRefreshCoordinator(
      refresh: () => ref.read(storeAccessProvider.notifier).refresh(),
      scheduler: ref.read(permissionRefreshSchedulerProvider),
    );
  }

  @override
  void dispose() {
    _coordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
