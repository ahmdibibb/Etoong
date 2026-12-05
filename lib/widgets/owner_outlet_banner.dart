import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_theme.dart';
import '../features/devices/providers/device_providers.dart';
import '../providers/branch_provider.dart';
import '../providers/rbac_provider.dart';
import '../providers/workspace_provider.dart';

/// Pita tetap di bawah header konteks saat Pemilik masuk ke ruang kerja outlet (U4).
class OwnerOutletBanner extends ConsumerWidget {
  const OwnerOutletBanner({super.key});

  static const Color surfaceColor = AppColors.accentSurface;
  static const Color textColor = AppColors.textPrimary;
  static const Color buttonBackground = AppColors.primary;
  static const Color buttonForeground = Colors.white;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentRoleProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final showBanner =
        isOwnerRole(role) &&
        cashierMode != true &&
        workspace == OwnerWorkspace.outlet;
    if (!showBanner) return const SizedBox.shrink();

    final branchName = ref.watch(activeBranchNameProvider).trim();
    final label = branchName.isEmpty
        ? 'Anda di outlet aktif'
        : 'Anda di outlet $branchName';
    final theme = Theme.of(context);

    final labelWidget = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.storefront_rounded, size: 18, color: textColor),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );

    final backButton = FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: buttonBackground,
        foregroundColor: buttonForeground,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () {
        final messenger = ScaffoldMessenger.maybeOf(context);
        ref.read(workspaceProvider.notifier).enterPusat();
        GoRouter.maybeOf(context)?.go('/business');
        messenger?.showSnackBar(
          const SnackBar(content: Text('Kembali ke Ringkasan Usaha.')),
        );
      },
      child: const Text(
        'Kembali ke Ringkasan Usaha',
        textAlign: TextAlign.center,
      ),
    );

    return Material(
      key: const ValueKey('owner-outlet-banner'),
      color: surfaceColor,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppColors.accent.withValues(alpha: 0.3)),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 560) {
              return Row(
                children: [
                  Expanded(child: labelWidget),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.45,
                    ),
                    child: backButton,
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                labelWidget,
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: backButton,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
