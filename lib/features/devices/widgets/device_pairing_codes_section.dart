import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import 'device_input_dialog.dart';
import 'device_pairing_code_result_dialog.dart';

class DevicePairingCodesSection extends ConsumerStatefulWidget {
  const DevicePairingCodesSection({super.key, this.initialBranchId});

  final String? initialBranchId;

  @override
  ConsumerState<DevicePairingCodesSection> createState() =>
      _DevicePairingCodesSectionState();
}

class _DevicePairingCodesSectionState
    extends ConsumerState<DevicePairingCodesSection> {
  String? _branchId;
  bool _busy = false;
  String? _error;

  Future<Branch?> _chooseBranch(List<Branch> branches) => showDialog<Branch>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: const Text('Pilih cabang'),
      children: [
        for (final branch in branches)
          ListTile(
            minTileHeight: 48,
            title: Text(branch.name),
            onTap: () => Navigator.of(dialogContext).pop(branch),
          ),
      ],
    ),
  );

  bool _sameOwner(String? userId) =>
      mounted &&
      ref.read(currentUserIdProvider) == userId &&
      ref.read(currentRoleProvider) == 'owner';

  Future<void> _create(List<Branch> branches, {Branch? preferredBranch}) async {
    if (_busy) return;
    final owner = ref.read(currentUserIdProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final branch =
          preferredBranch ??
          (branches.length == 1
              ? branches.single
              : await _chooseBranch(branches));
      if (branch == null || !mounted || !_sameOwner(owner)) return;
      final password = await askDeviceInput(
        context,
        title: 'Buat kode pasang',
        description: 'Cabang: ${branch.name}',
        action: 'Buat kode',
        password: true,
      );
      if (password == null || !_sameOwner(owner)) return;
      final pairing = await ref
          .read(deviceServiceProvider)
          .createPairingCode(branch.id, password);
      if (!mounted || !_sameOwner(owner)) return;
      ref.invalidate(pairingCodesProvider(branch.id));
      setState(() => _branchId = branch.id);
      await showDialog<void>(
        context: context,
        builder: (_) => Consumer(
          builder: (context, ref, _) {
            if (ref.watch(currentUserIdProvider) != owner ||
                ref.watch(currentRoleProvider) != 'owner') {
              return AlertDialog(
                content: const Text('Sesi Pemilik sudah berubah.'),
                actions: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Tutup'),
                  ),
                ],
              );
            }
            return DevicePairingCodeResultDialog(pairing: pairing);
          },
        ),
      );
    } catch (error) {
      if (_sameOwner(owner)) setState(() => _error = _pairingError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(Branch branch, PairingCode code) async {
    if (_busy) return;
    final owner = ref.read(currentUserIdProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Cabut kode pasang?'),
          content: const Text('Kode ini tidak akan bisa dipakai lagi.'),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Cabut kode'),
            ),
          ],
        ),
      );
      if (confirmed != true || !_sameOwner(owner)) return;
      await ref.read(deviceServiceProvider).revokePairingCode(code.id);
      if (_sameOwner(owner)) ref.invalidate(pairingCodesProvider(branch.id));
    } catch (error) {
      if (_sameOwner(owner)) setState(() => _error = _pairingError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _pairingError(Object error) {
    if (isNetworkError(error)) return userMessage(error);
    return switch (error) {
      AuthException(code: 'invalid_credentials') => 'Kata sandi salah.',
      PostgrestException(code: '53400') =>
        'Terlalu banyak aksi perangkat. Coba lagi nanti.',
      _ => userMessage(
        error,
        fallback: 'Kode pasang belum bisa dikelola. Coba lagi.',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final branches = ref.watch(branchesProvider);
    final offline = ref.watch(isOfflineProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Text(
          'Kode pasang aktif',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        branches.when(
          loading: () => const CircularProgressIndicator(),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Daftar cabang tidak dapat dimuat.'),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: offline
                    ? null
                    : () => ref.invalidate(branchesProvider),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
          data: (all) {
            final owned = all
                .where((b) => b.isActive && b.role == 'owner')
                .toList();
            if (owned.isEmpty) {
              return const Text('Tidak ada cabang aktif milik Anda.');
            }
            final initialBranchId = widget.initialBranchId?.trim() ?? '';
            final requestedId = _branchId ?? initialBranchId;
            final requested = owned
                .where((b) => b.id == requestedId)
                .firstOrNull;
            if (initialBranchId.isNotEmpty && requested == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Cabang yang dipilih belum tersedia.'),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: offline
                        ? null
                        : () => ref.invalidate(branchesProvider),
                    child: const Text('Muat ulang cabang'),
                  ),
                ],
              );
            }
            final branch =
                requested ??
                owned.where((b) => b.isCurrent).firstOrNull ??
                owned.first;
            final codes = ref.watch(pairingCodesProvider(branch.id));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: offline || _busy
                      ? null
                      : () => _create(
                          owned,
                          preferredBranch: initialBranchId.isEmpty
                              ? null
                              : requested,
                        ),
                  child: const Text('Buat kode pasang'),
                ),
                if (owned.length > 1)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _busy
                        ? null
                        : () async {
                            final chosen = await _chooseBranch(owned);
                            if (mounted && chosen != null) {
                              setState(() {
                                _branchId = chosen.id;
                                _error = null;
                              });
                            }
                          },
                    icon: const Icon(Icons.keyboard_arrow_down),
                    label: Text('Cabang: ${branch.name}'),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('Cabang: ${branch.name}'),
                  ),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: const TextStyle(color: AppColors.errorText),
                    ),
                  ),
                codes.when(
                  loading: () => const CircularProgressIndicator(),
                  error: (_, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Daftar kode pasang tidak dapat dimuat.'),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: offline
                            ? null
                            : () => ref.invalidate(
                                pairingCodesProvider(branch.id),
                              ),
                        child: const Text('Muat ulang kode'),
                      ),
                    ],
                  ),
                  data: (list) => list.isEmpty
                      ? const Text('Belum ada kode pasang aktif.')
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final code in list)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  'Dibuat ${pairingCodeTime(code.createdAt)}',
                                ),
                                subtitle: Text(
                                  'Berlaku sampai ${pairingCodeTime(code.expiresAt)}',
                                ),
                                trailing: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: offline || _busy
                                      ? null
                                      : () => _revoke(branch, code),
                                  child: const Text('Cabut'),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
