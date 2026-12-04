import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../utils/currency_formatter.dart';
import '../signed_sales_chart_scale.dart';

/// Satu seri data pada [AppLineChart].
class AppLineChartSeries {
  const AppLineChartSeries({
    required this.label,
    required this.values,
    this.color,
    this.dashArray,
  });

  final String label;
  final List<double> values;
  final Color? color;
  final List<int>? dashArray;
}

/// Komponen line chart bersama yang mengikuti spesifikasi "Line charts" di `DESIGN.md`.
class AppLineChart extends StatelessWidget {
  const AppLineChart({
    super.key,
    required this.series,
    required this.xLabels,
    this.tooltipLabels,
    this.axisFormatter,
    this.valueFormatter,
    this.showValueTable,
    this.minHeight = 180,
    this.expand = false,
    this.minXLabelStep = 1,
    this.highlightLastXLabel = false,
    this.emptyText = 'Tidak ada data untuk digrafikkan',
  });

  final List<AppLineChartSeries> series;
  final List<String> xLabels;
  final List<String>? tooltipLabels;
  final String Function(double value)? axisFormatter;
  final String Function(double value)? valueFormatter;
  final bool? showValueTable;
  final double minHeight;
  final bool expand;
  final int minXLabelStep;
  final bool highlightLastXLabel;
  final String emptyText;

  static Color defaultSeriesColor(int index) {
    return switch (index) {
      0 => AppColors.accent,
      1 => AppColors.chartSeries2,
      _ => AppColors.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final pointCount = series.fold<int>(
      0,
      (maxLen, s) => math.max(maxLen, s.values.length),
    );
    if (series.isEmpty || pointCount == 0) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Center(
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    final allValues = <double>[for (final s in series) ...s.values];
    final scale = SignedSalesChartScale(allValues);
    final formatAxis =
        axisFormatter ?? SignedSalesChartScale.formatCompactAxisAmount;
    final formatValue = valueFormatter ?? (v) => formatCurrency(v.round());
    final hasMultipleSeries = series.length >= 2;
    final autoTable =
        MediaQuery.sizeOf(context).width >= AppTheme.kLargeTabletBreakpoint &&
        pointCount <= 12;
    final shouldShowTable = showValueTable ?? autoTable;

    final chartWidget = _buildChart(
      context: context,
      scale: scale,
      pointCount: pointCount,
      formatAxis: formatAxis,
      formatValue: formatValue,
      hasMultipleSeries: hasMultipleSeries,
    );

    final chartBox = SizedBox(
      height: minHeight,
      width: double.infinity,
      child: chartWidget,
    );

    if (!hasMultipleSeries && !shouldShowTable) {
      return chartBox;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (hasMultipleSeries) ...[
          _ChartLegend(series: series),
          const SizedBox(height: 10),
        ],
        if (expand) Expanded(child: chartBox) else chartBox,
        if (shouldShowTable) ...[
          const SizedBox(height: 12),
          _ChartValueTable(
            series: series,
            xLabels: xLabels,
            pointCount: pointCount,
            valueFormatter: formatAxis,
          ),
        ],
      ],
    );
  }

  Widget _buildChart({
    required BuildContext context,
    required SignedSalesChartScale scale,
    required int pointCount,
    required String Function(double) formatAxis,
    required String Function(double) formatValue,
    required bool hasMultipleSeries,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final bottomLabelStyle = (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
        .copyWith(color: AppColors.textSecondary)
        .tnum;
    final tooltipStyle = (textTheme.labelSmall ?? const TextStyle(fontSize: 12))
        .copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w600)
        .tnum;
    final tipHeaders = tooltipLabels ?? xLabels;
    final bottomReserved = math.max(
      26.0,
      MediaQuery.textScalerOf(context).scale(14) + 12,
    );

    return LineChart(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      LineChartData(
        minX: -0.5,
        maxX: (pointCount - 1) + 0.5,
        minY: scale.minY,
        maxY: scale.maxY,
        extraLinesData: scale.hasNegative
            ? SignedSalesChartScale.zeroLine
            : const ExtraLinesData(),
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: scale.interval,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: scale.amountTitles(context, formatter: formatAxis),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: bottomReserved,
              getTitlesWidget: (value, meta) {
                if (value % 1 != 0) return const SizedBox.shrink();
                final index = value.toInt();
                if (index < 0 || index >= xLabels.length) {
                  return const SizedBox.shrink();
                }
                if (!showSalesDayLabel(
                  context,
                  meta,
                  index,
                  xLabels.length,
                  minStep: minXLabelStep,
                )) {
                  return const SizedBox.shrink();
                }
                final isLast = highlightLastXLabel && index == xLabels.length - 1;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    xLabels[index],
                    style: bottomLabelStyle.copyWith(
                      color: isLast
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: isLast ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => AppColors.primary,
            tooltipBorder: BorderSide.none,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItems: (touchedSpots) => [
              for (final spot in touchedSpots)
                LineTooltipItem(
                  _tooltipText(
                    spot: spot,
                    tipHeaders: tipHeaders,
                    formatValue: formatValue,
                    hasMultipleSeries: hasMultipleSeries,
                  ),
                  tooltipStyle,
                ),
            ],
          ),
        ),
        lineBarsData: [
          for (var i = 0; i < series.length; i++)
            _buildBarData(
              seriesIndex: i,
              item: series[i],
              hasMultipleSeries: hasMultipleSeries,
            ),
        ],
      ),
    );
  }

  String _tooltipText({
    required LineBarSpot spot,
    required List<String> tipHeaders,
    required String Function(double) formatValue,
    required bool hasMultipleSeries,
  }) {
    final idx = spot.spotIndex;
    final header = idx >= 0 && idx < tipHeaders.length ? tipHeaders[idx] : '';
    final formatted = formatValue(spot.y);
    final label = spot.barIndex >= 0 && spot.barIndex < series.length
        ? series[spot.barIndex].label
        : '';
    if (hasMultipleSeries && label.isNotEmpty) {
      return header.isEmpty ? '$label: $formatted' : '$header\n$label: $formatted';
    }
    return header.isEmpty ? formatted : '$header\n$formatted';
  }

  LineChartBarData _buildBarData({
    required int seriesIndex,
    required AppLineChartSeries item,
    required bool hasMultipleSeries,
  }) {
    final seriesColor = item.color ?? defaultSeriesColor(seriesIndex);
    final spots = [
      for (var i = 0; i < item.values.length; i++)
        FlSpot(i.toDouble(), item.values[i]),
    ];
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      preventCurveOverShooting: true,
      color: seriesColor,
      barWidth: 2.5,
      isStrokeCapRound: true,
      dashArray: item.dashArray,
      dotData: FlDotData(
        show: true,
        getDotPainter: (spot, percent, barData, index) {
          final isNegative = spot.y < 0;
          return FlDotCirclePainter(
            radius: 4,
            color: isNegative ? AppColors.error : AppColors.surface,
            strokeWidth: 2,
            strokeColor: isNegative ? AppColors.error : seriesColor,
          );
        },
      ),
      belowBarData: hasMultipleSeries
          ? BarAreaData(show: false)
          : BarAreaData(
              show: true,
              applyCutOffY: true,
              cutOffY: 0,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.chartMuted,
                  AppColors.chartMuted.withValues(alpha: 0),
                ],
              ),
            ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend({required this.series});

  final List<AppLineChartSeries> series;

  @override
  Widget build(BuildContext context) {
    final textStyle = (Theme.of(context).textTheme.bodySmall ??
            const TextStyle(fontSize: 12))
        .copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w500,
        );

    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        for (var i = 0; i < series.length; i++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: series[i].color ?? AppLineChart.defaultSeriesColor(i),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(series[i].label, style: textStyle),
              ),
            ],
          ),
      ],
    );
  }
}

class _ChartValueTable extends StatelessWidget {
  const _ChartValueTable({
    required this.series,
    required this.xLabels,
    required this.pointCount,
    required this.valueFormatter,
  });

  final List<AppLineChartSeries> series;
  final List<String> xLabels;
  final int pointCount;
  final String Function(double) valueFormatter;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final headerStyle = (textTheme.labelSmall ?? const TextStyle(fontSize: 12))
        .copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w600)
        .tnum;
    final labelStyle = (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
        .copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600);
    final cellStyle = (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
        .copyWith(color: AppColors.textPrimary)
        .tnum;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: const TableBorder(
              horizontalInside: BorderSide(color: AppColors.border),
              verticalInside: BorderSide(color: AppColors.border),
            ),
            children: [
              TableRow(
                decoration: const BoxDecoration(color: AppColors.surfaceMuted),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text('Seri', style: headerStyle),
                  ),
                  for (var i = 0; i < pointCount; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text(
                        i < xLabels.length ? xLabels[i] : '${i + 1}',
                        textAlign: TextAlign.right,
                        style: headerStyle,
                      ),
                    ),
                ],
              ),
              for (var sIdx = 0; sIdx < series.length; sIdx++)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color:
                                  series[sIdx].color ??
                                  AppLineChart.defaultSeriesColor(sIdx),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(series[sIdx].label, style: labelStyle),
                        ],
                      ),
                    ),
                    for (var i = 0; i < pointCount; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          i < series[sIdx].values.length
                              ? valueFormatter(series[sIdx].values[i])
                              : '-',
                          textAlign: TextAlign.right,
                          style:
                              i < series[sIdx].values.length &&
                                  series[sIdx].values[i] < 0
                              ? cellStyle.copyWith(
                                  color: AppColors.onErrorSurface,
                                )
                              : cellStyle,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
