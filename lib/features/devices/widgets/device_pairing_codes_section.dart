import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_access.dart';
import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/anchored_select.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import 'device_input_dialog.dart';
import 'device_pairing_code_result_dialog.dart';

class DevicePairingCodesSection extends ConsumerStatefulWidget {
  const DevicePairingCodesSection({
    super.key,
    this.initialBranchId,
    this.embedded = false,
    this.onActiveCodesDecreased,
  });

  final String? initialBranchId;
  final bool embedded;
  final VoidCallback? onActiveCodesDecreased;

  @override
  ConsumerState<DevicePairingCodesSection> createState() =>
      DevicePairingCodesSectionState();
}

class DevicePairingCodesSectionState
    extends ConsumerState<DevicePairingCodesSection> {
  String? _branchId;
  String? _visibleBranchId;
  String? _revokingCodeId;
  bool _busy = false;
  String? _error;

  bool _sameOwner(String? userId) =>
      mounted &&
      userId != null &&
      ref.read(currentUserIdProvider) == userId &&
      ref.read(currentRoleProvider) == 'owner';

  Future<void> refreshCodes() async {
    final branchId = _visibleBranchId;
    if (branchId == null || ref.read(isOfflineProvider)) return;
    final provider = pairingCodesProvider(branchId);
    if (!ref.read(provider).isLoading) ref.invalidate(provider);
    try {
      await ref.read(provider.future);
    } catch (_) {
      // The list shows the request error and offers a retry.
    }
  }

  Future<void> _create(Branch branch) async {
    if (_busy) return;
    final owner = ref.read(currentUserIdProvider);
    if (!_sameOwner(owner)) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final navigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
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
      container.invalidate(pairingCodesProvider(branch.id));
      bool hasSameScope() =>
          navigator.mounted &&
          identical(
            ProviderScope.containerOf(navigator.context, listen: false),
            container,
          );
      var canReveal =
          hasSameScope() && container.read(currentUserIdProvider) == owner;
      if (canReveal) {
        final waits = <Future<Object?>>[
          if (container.exists(appAccessProvider) &&
              container.read(appAccessProvider).isLoading)
            container.read(appAccessProvider.future),
          if (container.exists(storeAccessProvider) &&
              container.read(storeAccessProvider).isLoading)
            container.read(storeAccessProvider.future),
        ];
        if (waits.isNotEmpty) {
          try {
            await Future.wait(waits).timeout(const Duration(seconds: 5));
          } catch (_) {
            canReveal = false;
          }
          // Attach the dialog after redirects triggered by auth/permission settle.
          await WidgetsBinding.instance.endOfFrame;
        }
      }
      const unavailable =
          'Kode dibuat tetapi tidak dapat ditampilkan. Cabut kode dari daftar lalu buat ulang.';
      if (!navigator.mounted || !hasSameScope()) {
        if (messenger?.mounted == true) {
          messenger!.showSnackBar(const SnackBar(content: Text(unavailable)));
        }
        return;
      }
      await showDialog<void>(
        context: navigator.context,
        builder: (_) => Consumer(
          builder: (context, ref, _) {
            canReveal =
                canReveal &&
                ref.watch(currentUserIdProvider) == owner &&
                ref.watch(currentRoleProvider) == 'owner' &&
                !(container.exists(storeAccessProvider) &&
                    ref.watch(storeAccessProvider).isLoading);
            if (!canReveal) {
              return AlertDialog(
                scrollable: true,
                content: const Text(unavailable),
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
    final container = ProviderScope.containerOf(context, listen: false);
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
      _revokingCodeId = code.id;
      await ref.read(deviceServiceProvider).revokePairingCode(code.id);
      container.invalidate(pairingCodesProvider(branch.id));
    } catch (error) {
      _revokingCodeId = null;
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
    _visibleBranchId = null;
    final branches = ref.watch(branchesProvider);
    final offline = ref.watch(isOfflineProvider);
    final role = ref.watch(currentRoleProvider);
    final roleResolved = ref.watch(roleResolvedProvider);
    final canManage = !offline && roleResolved && isOwnerRole(role);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Kode pasang',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Kode pasang aktif berlaku sementara untuk memasang perangkat kasir baru.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        branches.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Daftar cabang tidak dapat dimuat.'),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: !canManage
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
            final inPusat =
                !roleResolved ||
                (isOwnerRole(role) &&
                    resolveEffectiveWorkspace(
                          role: role,
                          cashierMode: ref.watch(cashierModeProvider),
                          readWorkspace: () => ref.watch(workspaceProvider),
                        ) ==
                        OwnerWorkspace.pusat);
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
                    onPressed: !canManage
                        ? null
                        : () => ref.invalidate(branchesProvider),
                    child: const Text('Muat ulang cabang'),
                  ),
                ],
              );
            }
            final current = owned.where((b) => b.isCurrent).firstOrNull;
            final branch = owned.length == 1
                ? owned.first
                : (requested ?? (inPusat ? null : (current ?? owned.first)));
            _visibleBranchId = branch?.id;
            final provider = branch == null
                ? null
                : pairingCodesProvider(branch.id);
            final codes = provider == null ? null : ref.watch(provider);
            if (provider != null) {
              ref.listen(provider, (previous, next) {
                final before = previous?.value;
                final after = next.asData?.value;
                if (after == null || before == null) return;
                final revoked = _revokingCodeId;
                final oldCount = before
                    .where((code) => code.id != revoked)
                    .length;
                final newCount = after
                    .where((code) => code.id != revoked)
                    .length;
                if (!after.any((code) => code.id == revoked)) {
                  _revokingCodeId = null;
                }
                if (newCount < oldCount) widget.onActiveCodesDecreased?.call();
              });
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (owned.length > 1) ...[
                  AnchoredSelect<String>(
                    label: 'Cabang',
                    value: branch?.id,
                    placeholder: 'Pilih outlet',
                    enabled: canManage && !_busy,
                    options: [
                      for (final item in owned)
                        AnchoredSelectOption(value: item.id, label: item.name),
                    ],
                    onChanged: (nextId) {
                      setState(() {
                        _branchId = nextId;
                        _error = null;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Cabang: ${branch!.name}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: !canManage || _busy || branch == null
                      ? null
                      : () => _create(branch),
                  child: const Text('Buat kode pasang'),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: const TextStyle(color: AppColors.onErrorSurface),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Kode pasang aktif',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (context.isTablet)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: !canManage || branch == null
                            ? null
                            : refreshCodes,
                        child: const Text('Segarkan'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (codes == null)
                  const Text(
                    'Pilih outlet untuk melihat dan membuat kode pasang.',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  )
                else
                  codes.when(
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                    error: (_, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Daftar kode pasang tidak dapat dimuat.'),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: !canManage
                              ? null
                              : () => ref.invalidate(
                                  pairingCodesProvider(branch!.id),
                                ),
                          child: const Text('Muat ulang kode'),
                        ),
                      ],
                    ),
                    data: (list) => list.isEmpty
                        ? const Text(
                            'Belum ada kode pasang aktif.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < list.length; i++) ...[
                                if (i > 0) const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceLight,
                                    borderRadius: BorderRadius.circular(
                                      AppTheme.radiusSm,
                                    ),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Dibuat ${pairingCodeTime(list[i].createdAt)}',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Berlaku sampai ${pairingCodeTime(list[i].expiresAt)}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(48, 48),
                                        ),
                                        onPressed: !canManage || _busy
                                            ? null
                                            : () => _revoke(branch!, list[i]),
                                        child: const Text('Cabut'),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
              ],
            );
          },
        ),
      ],
    );
    if (widget.embedded) return content;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: content,
    );
  }
}
