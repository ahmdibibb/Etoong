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
import '../utils/responsive.dart';

class BranchEmployeeHeader extends ConsumerWidget {
  const BranchEmployeeHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branchName = ref.watch(activeBranchNameProvider);
    final employeeName =
        ref.watch(profileProvider).asData?.value?.fullName.trim() ?? '';
    final canOpenBranches =
        ref.watch(cashierModeProvider) == false &&
        (ref
                .watch(branchesProvider)
                .asData
                ?.value
                .any((branch) => branch.canManage) ??
            false);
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
                  child: Row(
                    children: [
                      if (branchName.isNotEmpty)
                        Flexible(
                          child: canOpenBranches
                              ? TextButton(
                                  style: TextButton.styleFrom(
                                    alignment: AlignmentDirectional.centerStart,
                                    minimumSize: const Size(48, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    visualDensity: VisualDensity.standard,
                                  ),
                                  onPressed: () => context.go('/branches'),
                                  child: name(branchName, link: true),
                                )
                              : name(branchName),
                        ),
                      if (branchName.isNotEmpty && employeeName.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ExcludeSemantics(child: name('·')),
                        ),
                      if (employeeName.isNotEmpty)
                        Flexible(child: name(employeeName)),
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
