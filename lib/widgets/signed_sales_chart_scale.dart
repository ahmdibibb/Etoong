import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';

class SignedSalesChartScale {
  SignedSalesChartScale(Iterable<num> amounts) {
    var low = 0.0;
    var high = 0.0;
    for (final amount in amounts) {
      low = math.min(low, amount.toDouble());
      high = math.max(high, amount.toDouble());
    }
    final span = high - low;
    hasNegative = low < 0;
    final padding = math.max(1.0, span / 8);
    minY = low - padding;
    maxY = high + padding;
    final step = math.max(1.0, span / 5);
    final unit = math.pow(10, (math.log(step) / math.ln10).floor());
    interval = ([1, 2, 2.5, 5, 10].firstWhere((n) => n * unit >= step) * unit)
        .toDouble();
  }

  late final double minY;
  late final double maxY;
  late final double interval;
  late final bool hasNegative;

  static final zeroLine = ExtraLinesData(
    horizontalLines: [
      HorizontalLine(y: 0, color: AppColors.textSecondary, strokeWidth: 1.5),
    ],
  );

  AxisTitles amountTitles(
    BuildContext context, {
    String Function(double value)? formatter,
  }) {
    final format = formatter ?? formatCompactAxisAmount;
    final baseStyle = Theme.of(context).textTheme.bodySmall;
    final style = (baseStyle ?? const TextStyle(fontSize: 12))
        .copyWith(fontSize: 11, color: AppColors.textSecondary)
        .tnum;
    final textScaler = MediaQuery.textScalerOf(context);
    final ruler = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    );
    var width = 0.0;
    final samples = <double>[
      minY,
      maxY,
      0,
      minY / 2,
      maxY / 2,
    ];
    for (final edge in samples) {
      ruler.text = TextSpan(text: format(edge), style: style);
      ruler.layout();
      width = math.max(width, ruler.width);
    }
    ruler.dispose();
    return AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        minIncluded: false,
        maxIncluded: false,
        reservedSize: width.ceilToDouble() + 8,
        interval: interval,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          space: 4,
          child: Text(format(value), style: style),
        ),
      ),
    );
  }

  static String formatCompactAxisAmount(double value) {
    final amount = value.round();
    if (amount == 0) return '0';
    final sign = amount < 0 ? '-' : '';
    final abs = amount.abs();
    if (abs >= 1000000000) {
      return '$sign${_compactUnit(abs / 1000000000)} M';
    }
    if (abs >= 1000000) {
      return '$sign${_compactUnit(abs / 1000000)} jt';
    }
    if (abs >= 1000) {
      return '$sign${_compactUnit(abs / 1000)} rb';
    }
    return '$sign$abs';
  }

  static String _compactUnit(double value) {
    if ((value - value.round()).abs() < 0.05) {
      return '${value.round()}';
    }
    return value.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');
  }
}

bool showSalesDayLabel(
  BuildContext context,
  TitleMeta meta,
  int index,
  int length, {
  int minStep = 1,
}) {
  final fontSize = MediaQuery.textScalerOf(context).scale(11);
  final step = math.max(
    minStep,
    (fontSize * 3 * length / math.max(1, meta.parentAxisSize)).ceil(),
  );
  return index % step == 0;
}
