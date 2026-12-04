import 'package:flutter/material.dart';

import '../config/app_theme.dart';

enum AppBadgeTone { success, warning, error, info, neutral }

/// Badge status bersama sesuai token `badge-*` di `DESIGN.md` (radius `full`, kontras >= 4.5:1).
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.tone = AppBadgeTone.neutral,
    this.showDot = false,
    this.icon,
    this.compact = false,
  });

  final String label;
  final AppBadgeTone tone;
  final bool showDot;
  final IconData? icon;
  final bool compact;

  ({Color bg, Color fg, Color dot}) _palette() {
    return switch (tone) {
      AppBadgeTone.success => (
        bg: AppColors.successSurface,
        fg: AppColors.onSuccessSurface,
        dot: AppColors.success,
      ),
      AppBadgeTone.warning => (
        bg: AppColors.warningSurface,
        fg: AppColors.onWarningSurface,
        dot: AppColors.warning,
      ),
      AppBadgeTone.error => (
        bg: AppColors.errorSurface,
        fg: AppColors.onErrorSurface,
        dot: AppColors.error,
      ),
      AppBadgeTone.info => (
        bg: AppColors.infoSurface,
        fg: AppColors.onInfoSurface,
        dot: AppColors.info,
      ),
      AppBadgeTone.neutral => (
        bg: AppColors.surfaceMuted,
        fg: AppColors.textSecondary,
        dot: AppColors.textSecondary,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = _palette();
    final baseStyle = Theme.of(context).textTheme.labelSmall;
    final textStyle = (baseStyle ?? const TextStyle(fontSize: 12))
        .copyWith(color: colors.fg, fontWeight: FontWeight.w600)
        .tnum;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: colors.dot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: colors.fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(label, style: textStyle),
          ),
        ],
      ),
    );
  }
}
