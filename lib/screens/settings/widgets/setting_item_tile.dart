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
    final effectiveIconColor = iconColor ?? const Color(0xFF334155);
    final effectiveIconBgColor = iconBgColor ?? const Color(0xFFF1F5F9);
    final wrapTitle =
        inPane || MediaQuery.textScalerOf(context).scale(14) >= 21;

    return Semantics(
      selected: inPane ? selected : null,
      child: Material(
        color: selected ? AppColors.accentContainer : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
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
                            borderRadius: BorderRadius.circular(10),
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
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.2,
                            ),
                            maxLines: wrapTitle ? null : 1,
                            overflow: wrapTitle ? null : TextOverflow.ellipsis,
                          ),
                          if (!inPane) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: Color(0xFF64748B),
                                height: 1.25,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Trailing section (badge + chevron) with clean horizontal alignment
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (trailingBadge != null) ...[
                            const SizedBox(width: 8),
                            // Badge boleh menyusut: pada text scale 2.0 label
                            // panjang tidak mendorong chevron keluar baris.
                            Flexible(child: trailingBadge!),
                          ],
                          const SizedBox(width: 8),
                          Icon(
                            selected
                                ? Icons.check_rounded
                                : Icons.chevron_right_rounded,
                            color: selected
                                ? AppColors.accent
                                : const Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (showDivider)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: 68,
                  endIndent: 16,
                  color: Color(0xFFF1F5F9),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
