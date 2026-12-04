import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Satu metrik pada [AppKpiStrip].
class AppKpiItem {
  const AppKpiItem({
    required this.label,
    required this.value,
    this.subtitle,
    this.footer,
    this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.valueColor,
    this.highlightWarning = false,
  });

  final String label;
  final String value;
  final String? subtitle;
  final Widget? footer;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Color? valueColor;
  final bool highlightWarning;
}

/// Strip KPI bersama (permukaan putih datar, radius `12`, dipisah hairline `1px`).
class AppKpiStrip extends StatelessWidget {
  const AppKpiStrip({
    super.key,
    required this.items,
    this.useLargeValue = false,
  });

  final List<AppKpiItem> items;
  final bool useLargeValue;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final visible = items.take(4).toList(growable: false);

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final width = constraints.maxWidth;
          final int columns;
          if (visible.length == 1) {
            columns = 1;
          } else if (scale >= 1.5) {
            columns = width >= 540 ? 2 : 1;
          } else if (width >= 720) {
            columns = visible.length;
          } else if (width >= 320) {
            columns = 2;
          } else {
            columns = 1;
          }

          if (columns == 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < visible.length; i++) ...[
                  if (i > 0) const Divider(height: 1, thickness: 1),
                  _KpiCell(
                    item: visible[i],
                    useLargeValue: useLargeValue,
                    fitValueOnSingleLine: false,
                  ),
                ],
              ],
            );
          }

          final rows = <List<AppKpiItem>>[];
          for (var i = 0; i < visible.length; i += columns) {
            rows.add(
              visible.sublist(i, (i + columns).clamp(0, visible.length)),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var r = 0; r < rows.length; r++) ...[
                if (r > 0) const Divider(height: 1, thickness: 1),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0)
                          const VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: AppColors.border,
                          ),
                        Expanded(
                          child: c < rows[r].length
                              ? _KpiCell(
                                  item: rows[r][c],
                                  useLargeValue: useLargeValue,
                                  fitValueOnSingleLine: scale < 1.5,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _KpiCell extends StatelessWidget {
  const _KpiCell({
    required this.item,
    required this.useLargeValue,
    required this.fitValueOnSingleLine,
  });

  final AppKpiItem item;
  final bool useLargeValue;
  final bool fitValueOnSingleLine;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final labelStyle = (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
        .copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w500);
    final subStyle = (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
        .copyWith(
          color: item.highlightWarning
              ? AppColors.onWarningSurface
              : AppColors.textSecondary,
        );
    final valueBase = useLargeValue
        ? AppTextStyles.priceLg
        : AppTextStyles.priceMd;
    final valueStyle = valueBase
        .copyWith(
          color:
              item.valueColor ??
              (item.highlightWarning
                  ? AppColors.onWarningSurface
                  : AppColors.textPrimary),
        )
        .tnum;

    final valueText = Text(item.value, style: valueStyle);

    return Container(
      color: item.highlightWarning
          ? AppColors.warningSurface.withValues(alpha: 0.45)
          : null,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(item.label, style: labelStyle)),
              if (item.icon != null) ...[
                const SizedBox(width: 8),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: item.iconBackgroundColor ?? AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    item.icon,
                    size: 16,
                    color: item.iconColor ?? AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (fitValueOnSingleLine)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: valueText,
            )
          else
            valueText,
          if (item.subtitle != null) ...[
            const SizedBox(height: 4),
            Text(item.subtitle!, style: subStyle),
          ],
          if (item.footer != null) ...[const SizedBox(height: 4), item.footer!],
        ],
      ),
    );
  }
}
