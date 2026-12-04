import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';

class SettingItemTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final Color? iconBgColor;
  final Widget? customLeading;
  final String title;
  final String subtitle;
  final Widget? trailingBadge;
  final VoidCallback onTap;
  final bool showDivider;
  final bool inPane;
  final bool selected;

  const SettingItemTile({
    super.key,
    required this.icon,
    this.iconColor,
    this.iconBgColor,
    this.customLeading,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
    required this.onTap,
    this.showDivider = true,
    this.inPane = false,
    this.selected = false,
  });

  SettingItemTile withAction(VoidCallback onTap, {bool? selection}) =>
      SettingItemTile(
        key: key,
        icon: icon,
        iconColor: iconColor,
        iconBgColor: iconBgColor,
        customLeading: customLeading,
        title: title,
        subtitle: subtitle,
      trailingBadge: trailingBadge,
        onTap: onTap,
        showDivider: showDivider,
        inPane: selection != null,
        selected: selection ?? false,
      );

  @override
  Widget build(BuildContext context) {
    final effectiveIconColor = selected
        ? AppColors.primary
        : (iconColor ??
              (inPane ? AppColors.textSecondary : AppColors.textPrimary));
    final effectiveIconBgColor = selected
        ? AppColors.accentSurface
        : (iconBgColor ?? AppColors.surfaceMuted);
    final wrapTitle =
        inPane || MediaQuery.textScalerOf(context).scale(14) >= 21;

    return Semantics(
      selected: inPane ? selected : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? AppColors.accentSurface : Colors.transparent,
          borderRadius: inPane
              ? BorderRadius.circular(AppTheme.radiusMd)
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: inPane
                ? BorderRadius.circular(AppTheme.radiusMd)
                : null,
            hoverColor: AppColors.surfaceMuted,
            highlightColor: AppColors.surfaceMuted,
            splashColor: AppColors.surfaceMuted,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: inPane ? 12 : 16,
                      vertical: 12,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Leading container (custom or standardized icon container)
                        customLeading ??
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: effectiveIconBgColor,
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusMd,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                icon,
                                color: effectiveIconColor,
                                size: 20,
                              ),
                            ),
                        const SizedBox(width: 14),

                        // Title and Subtitle with clear typographic hierarchy
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: wrapTitle ? null : 1,
                                overflow: wrapTitle
                                    ? null
                                    : TextOverflow.ellipsis,
                              ),
                              if (!inPane) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                    color: AppColors.textSecondary,
                                    height: 1.25,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Trailing section (badge + chevron/check)
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (trailingBadge != null) ...[
                                const SizedBox(width: 8),
                                Flexible(child: trailingBadge!),
                              ],
                              const SizedBox(width: 8),
                              Icon(
                                selected
                                    ? Icons.check_rounded
                                    : Icons.chevron_right_rounded,
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (showDivider && !inPane)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppColors.border,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
