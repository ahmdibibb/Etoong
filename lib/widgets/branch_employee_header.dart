import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_theme.dart';
import '../features/devices/providers/device_providers.dart';
import '../features/lock/providers/lock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/branch_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/rbac_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/workspace_provider.dart';
import '../utils/responsive.dart';

class BranchEmployeeHeader extends ConsumerWidget {
  const BranchEmployeeHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branchName = ref.watch(activeBranchNameProvider);
    final employeeName =
        ref.watch(profileProvider).asData?.value?.fullName.trim() ?? '';
    final cashierMode = ref.watch(cashierModeProvider);
    final role = ref.watch(currentRoleProvider);
    final isOwner = isOwnerRole(role);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final isOwnerPusat =
        isOwner && cashierMode != true && workspace == OwnerWorkspace.pusat;
    final isOwnerOutlet =
        isOwner && cashierMode != true && workspace == OwnerWorkspace.outlet;
    final canOpenBranches =
        !isOwnerPusat &&
        !isOwnerOutlet &&
        (cashierMode == false || isOwner) &&
        (ref
                .watch(branchesProvider)
                .asData
                ?.value
                .any((branch) => branch.canManage) ??
            false);
    // B2: Pemilik di mode kasir beroperasi di cabang berbeda dari cabang perangkat.
    final currentBranchId = ref.watch(
      branchesProvider.select(
        (branches) => branches.asData?.value
            .where((branch) => branch.isCurrent)
            .firstOrNull
            ?.id,
      ),
    );
    final activeStoreId =
        currentBranchId ??
        ref.watch(profileProvider.select((p) => p.asData?.value?.storeId)) ??
        ref.watch(settingsProvider.select((s) => s.storeId));
    final deviceStoreId = cashierMode == true
        ? ref.watch(deviceRosterProvider.select((r) => r.asData?.value.storeId))
        : null;
    final showBranchMismatch =
        cashierMode == true &&
        deviceStoreId != null &&
        activeStoreId != null &&
        activeStoreId.isNotEmpty &&
        deviceStoreId != activeStoreId;
    final offline = ref.watch(isOfflineProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final maxLines = !context.isTablet && context.isLandscape ? 1 : 2;

    Widget name(String value, {bool link = false}) => Text(
      value,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelLarge?.copyWith(
        color: link ? colors.primary : colors.onSurface,
        decoration: link ? TextDecoration.underline : null,
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.light
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: Material(
        color: colors.surface,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppTheme.spacingMd,
              end: AppTheme.spacingSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isOwnerPusat)
                        Text(
                          employeeName.isEmpty
                              ? 'Ringkasan Usaha'
                              : 'Ringkasan Usaha · $employeeName',
                          maxLines: maxLines,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.onSurface,
                          ),
                        )
                      else if (isOwnerOutlet)
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            Text(
                              [
                                if (branchName.isNotEmpty) 'Outlet $branchName',
                                if (employeeName.isNotEmpty) employeeName,
                              ].join(' · '),
                              maxLines: maxLines,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: colors.onSurface,
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              onPressed: () {
                                ref
                                    .read(workspaceProvider.notifier)
                                    .enterPusat();
                                GoRouter.maybeOf(context)?.go('/business');
                              },
                              child: const Text('Ringkasan Usaha'),
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            if (branchName.isNotEmpty)
                              Flexible(
                                child: canOpenBranches
                                    ? TextButton(
                                        style: TextButton.styleFrom(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          minimumSize: const Size(48, 48),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          visualDensity: VisualDensity.standard,
                                        ),
                                        onPressed: () =>
                                            context.go('/branches'),
                                        child: name(branchName, link: true),
                                      )
                                    : name(branchName),
                              ),
                            if (branchName.isNotEmpty &&
                                employeeName.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: ExcludeSemantics(child: name('·')),
                              ),
                            if (employeeName.isNotEmpty)
                              Flexible(child: name(employeeName)),
                          ],
                        ),
                      if (showBranchMismatch)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.warningSurface,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Bukan cabang perangkat',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.warningOn,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox.square(
                  dimension: 48,
                  child: IconButton(
                    tooltip: offline
                        ? 'Kunci layar: butuh internet untuk membuka kunci.'
                        : 'Kunci layar',
                    onPressed: offline
                        ? null
                        : () => ref.read(lockProvider.notifier).lock(),
                    icon: const Icon(Icons.lock_outline_rounded, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
