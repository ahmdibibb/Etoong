import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_access.dart';
import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../widgets/anchored_select.dart';
import '../../employees/models/team_member.dart';
import '../../employees/providers/team_providers.dart';
import '../../employees/services/employee_service.dart';
import '../providers/device_providers.dart';
import 'make_cashier_device_action.dart';

/// Dialog terpusat untuk alur eksplisit "Jadikan perangkat ini kasir outlet".
class MakeCashierDeviceDialog extends ConsumerStatefulWidget {
  const MakeCashierDeviceDialog({super.key});

  @override
  ConsumerState<MakeCashierDeviceDialog> createState() =>
      _MakeCashierDeviceDialogState();
}

class _MakeCashierDeviceDialogState
    extends ConsumerState<MakeCashierDeviceDialog> {
  final _password = TextEditingController();
  final Map<String, AsyncValue<List<TeamMember>>> _branchTeams = {};

  String? _selectedBranchId;
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _hasSubmitError = false;
  String? _errorText;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadBranchTeam(String branchId) async {
    setState(() {
      _branchTeams[branchId] = const AsyncValue.loading();
    });
    try {
      final list = await ref.read(employeeServiceProvider).listTeam(branchId);
      if (!mounted) return;
      setState(() {
        _branchTeams[branchId] = AsyncValue.data(list);
      });
    } catch (error, stackTrace) {
      if (!mounted) return;
      setState(() {
        _branchTeams[branchId] = AsyncValue.error(error, stackTrace);
      });
    }
  }

  void _selectBranch(
    String branchId, {
    required bool inPusat,
    required String? currentBranchId,
  }) {
    setState(() {
      _selectedBranchId = branchId;
      _errorText = null;
      _hasSubmitError = false;
    });
    if (!inPusat &&
        branchId != currentBranchId &&
        !_branchTeams.containsKey(branchId)) {
      _loadBranchTeam(branchId);
    }
  }

  AsyncValue<List<TeamMember>> _resolveTeamAsync({
    required String branchId,
    required bool inPusat,
    required String? currentBranchId,
  }) {
    if (inPusat || branchId == currentBranchId) {
      return ref.watch(teamListProvider);
    }
    final cached = _branchTeams[branchId];
    if (cached != null) return cached;
    Future.microtask(() {
      if (mounted && !_branchTeams.containsKey(branchId)) {
        _loadBranchTeam(branchId);
      }
    });
    return const AsyncValue.loading();
  }

  Future<void> _submit({
    required Branch selectedBranch,
    required Branch? currentBranch,
  }) async {
    if (!mounted || _submitting) return;
    if (!isOwnerRole(ref.read(currentRoleProvider))) return;
    if (ref.read(isOfflineProvider)) {
      setState(() {
        _hasSubmitError = true;
        _errorText =
            'Sambungkan internet untuk menjadikan perangkat ini kasir outlet.';
      });
      return;
    }

    final password = _password.text;
    if (password.isEmpty) {
      setState(() {
        _hasSubmitError = false;
        _errorText = 'Masukkan kata sandi Pemilik.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _hasSubmitError = false;
      _errorText = null;
    });

    try {
      if (selectedBranch.id != currentBranch?.id) {
        final failure = await ref
            .read(branchesProvider.notifier)
            .switchBranch(selectedBranch.id);
        if (!mounted) return;
        if (failure != null) {
          setState(() {
            _submitting = false;
            _hasSubmitError = true;
            _errorText = failure;
          });
          return;
        }
      }

      final container = ProviderScope.containerOf(context, listen: false);
      final navigator = Navigator.of(context);
      final router = GoRouter.maybeOf(context);
      final user = ref.read(currentUserIdProvider);
      final storage = ref.read(deviceStorageProvider);
      await ref.read(deviceServiceProvider).registerDevice(password: password);
      container.invalidate(registeredDevicesProvider);
      container.invalidate(deviceTokenProvider);
      if (!navigator.mounted || container.read(currentUserIdProvider) != user) {
        return;
      }
      try {
        await storage.saveBranchLabel(
          selectedBranch.id,
          selectedBranch.organizationName,
          selectedBranch.name,
        );
      } catch (_) {
        // Nama lokal bersifat pelengkap; gagal menyimpan tidak membatalkan daftar.
      }
      if (!navigator.mounted || container.read(currentUserIdProvider) != user) {
        return;
      }
      await container.read(authNotifierProvider.notifier).signOut();
      if (!navigator.mounted) return;
      try {
        await container.read(appAccessProvider.future);
      } catch (_) {
        // Rute login perangkat tetap menangani pembacaan akses berikutnya.
      }
      if (!navigator.mounted) return;
      final currentUser = container.read(currentUserIdProvider);
      if (currentUser != null && currentUser != user) return;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        navigator.pop();
      }
      router?.go('/device-login');
    } catch (error) {
      if (!mounted) return;
      final mapped = mapDeviceConnectError(error);
      setState(() {
        _submitting = false;
        _hasSubmitError = true;
        _errorText = mapped.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final branchesAsync = ref.watch(branchesProvider);
    final role = ref.watch(currentRoleProvider);
    final roleResolved = ref.watch(roleResolvedProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final inPusat =
        !roleResolved ||
        (isOwnerRole(role) &&
            resolveEffectiveWorkspace(
                  role: role,
                  cashierMode: cashierMode,
                  readWorkspace: () => ref.watch(workspaceProvider),
                ) ==
                OwnerWorkspace.pusat);

    return PopScope(
      canPop: !_submitting,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    ),
                    child: const Icon(
                      Icons.phonelink_lock_outlined,
                      size: 26,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Jadikan perangkat ini kasir outlet',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'HP ini akan menjadi perangkat kasir. '
                  'Pemilik memantau dari perangkat lain.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                ...branchesAsync.when(
                  loading: () => _buildLoadingBody('Memuat daftar outlet…'),
                  error: (error, _) => _buildRetryOnlyBody(
                    message: userMessage(error),
                    onRetry: () => ref.invalidate(branchesProvider),
                  ),
                  data: (branches) {
                    final active = [
                      for (final branch in branches)
                        if (branch.isActive) branch,
                    ];
                    if (active.isEmpty) {
                      return [
                        const _StatusNotice(
                          isWarning: true,
                          title: 'Belum ada outlet aktif',
                          message:
                              'Aktifkan minimal satu outlet sebelum menjadikan perangkat ini kasir.',
                        ),
                        const SizedBox(height: 16),
                        _buildDialogActions(
                          primaryLabel: 'Tutup',
                          onPrimary: () => Navigator.of(context).pop(),
                        ),
                      ];
                    }

                    final currentBranch = active
                        .where((b) => b.isCurrent)
                        .firstOrNull;
                    final selectedBranch = active.length == 1
                        ? active.first
                        : active
                                  .where((b) => b.id == _selectedBranchId)
                                  .firstOrNull ??
                              (inPusat
                                  ? null
                                  : (currentBranch ?? active.first));

                    final teamAsync = selectedBranch == null
                        ? null
                        : _resolveTeamAsync(
                            branchId: selectedBranch.id,
                            inPusat: inPusat,
                            currentBranchId: currentBranch?.id,
                          );

                    return [
                      if (active.length > 1)
                        AnchoredSelect<String>(
                          label: 'Outlet',
                          value: selectedBranch?.id,
                          placeholder: 'Pilih outlet',
                          enabled: !_submitting,
                          options: [
                            for (final branch in active)
                              AnchoredSelectOption(
                                value: branch.id,
                                label: branch.name,
                              ),
                          ],
                          onChanged: (nextId) => _selectBranch(
                            nextId,
                            inPusat: inPusat,
                            currentBranchId: currentBranch?.id,
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusLg,
                            ),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Text(
                                'Outlet',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  selectedBranch!.name,
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      if (teamAsync == null) ...[
                        const SizedBox(height: 4),
                        _buildDialogActions(
                          primaryLabel: 'Jadikan kasir outlet',
                          onPrimary: null,
                        ),
                      ] else
                        ...teamAsync.when(
                          loading: () =>
                              _buildLoadingBody('Memeriksa karyawan outlet…'),
                          error: (error, _) => _buildRetryOnlyBody(
                            message: userMessage(error),
                            onRetry: () {
                              if (inPusat ||
                                  selectedBranch!.id == currentBranch?.id) {
                                ref.invalidate(teamListProvider);
                              } else {
                                _loadBranchTeam(selectedBranch.id);
                              }
                            },
                          ),
                          data: (team) {
                            final branch = selectedBranch!;
                            if (!hasEligibleOutletEmployee(
                              team,
                              storeId: branch.id,
                            )) {
                              return [
                                const _StatusNotice(
                                  isWarning: true,
                                  title: 'Belum ada karyawan',
                                  message:
                                      'Tambahkan minimal satu karyawan aktif selain Pemilik '
                                      '(Manajer, Kasir, atau Gudang) agar perangkat kasir bisa dipakai masuk.',
                                ),
                                const SizedBox(height: 18),
                                _buildDialogActions(
                                  primaryLabel: 'Tambah karyawan',
                                  onPrimary: () {
                                    final router = GoRouter.maybeOf(context);
                                    Navigator.of(context).pop();
                                    router?.push('/settings/karyawan');
                                  },
                                ),
                              ];
                            }

                            return [
                              TextField(
                                controller: _password,
                                enabled: !_submitting,
                                obscureText: _obscurePassword,
                                autocorrect: false,
                                enableSuggestions: false,
                                textInputAction: TextInputAction.done,
                                onSubmitted: !roleResolved
                                    ? null
                                    : (_) => _submit(
                                        selectedBranch: branch,
                                        currentBranch: currentBranch,
                                      ),
                                decoration: InputDecoration(
                                  labelText: 'Kata sandi Pemilik',
                                  suffixIcon: IconButton(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    tooltip: _obscurePassword
                                        ? 'Tampilkan kata sandi'
                                        : 'Sembunyikan kata sandi',
                                    onPressed: _submitting
                                        ? null
                                        : () => setState(
                                            () => _obscurePassword =
                                                !_obscurePassword,
                                          ),
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                              ),
                              if (_errorText != null) ...[
                                const SizedBox(height: 12),
                                _StatusNotice(
                                  isWarning: false,
                                  message: _errorText!,
                                ),
                              ],
                              if (_submitting) ...[
                                const SizedBox(height: 12),
                                Text(
                                  'Menghubungkan perangkat ini ke ${branch.name}…',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const LinearProgressIndicator(),
                              ],
                              const SizedBox(height: 18),
                              _buildDialogActions(
                                primaryLabel: _hasSubmitError
                                    ? 'Coba lagi'
                                    : 'Jadikan kasir outlet',
                                onPrimary: _submitting || !roleResolved
                                    ? null
                                    : () => _submit(
                                        selectedBranch: branch,
                                        currentBranch: currentBranch,
                                      ),
                              ),
                            ];
                          },
                        ),
                    ];
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildLoadingBody(String message) => [
    Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
    ),
    const SizedBox(height: 8),
    const LinearProgressIndicator(),
    const SizedBox(height: 18),
    _buildDialogActions(),
  ];

  List<Widget> _buildRetryOnlyBody({
    required String message,
    required VoidCallback onRetry,
  }) => [
    _StatusNotice(isWarning: false, message: message),
    const SizedBox(height: 18),
    _buildDialogActions(primaryLabel: 'Coba lagi', onPrimary: onRetry),
  ];

  Widget _buildDialogActions({String? primaryLabel, VoidCallback? onPrimary}) {
    return OverflowBar(
      alignment: MainAxisAlignment.end,
      spacing: 8,
      overflowSpacing: 8,
      children: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        if (primaryLabel != null)
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onPrimary,
            child: Text(primaryLabel),
          ),
      ],
    );
  }
}

class _StatusNotice extends StatelessWidget {
  const _StatusNotice({
    required this.isWarning,
    required this.message,
    this.title,
  });

  final bool isWarning;
  final String? title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final bg = isWarning ? const Color(0xFFFFFBEB) : const Color(0xFFFEF2F2);
    final border = isWarning
        ? AppColors.warning.withValues(alpha: 0.45)
        : AppColors.error.withValues(alpha: 0.35);
    final fg = isWarning ? AppColors.textPrimary : AppColors.onErrorSurface;
    final iconColor = isWarning ? AppColors.warning : AppColors.onErrorSurface;
    final icon = isWarning
        ? Icons.warning_amber_rounded
        : Icons.error_outline_rounded;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: TextStyle(fontSize: 13, color: fg, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
