import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../config/app_theme.dart';
import '../utils/currency_formatter.dart';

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

  AxisTitles amountTitles(BuildContext context) {
    const style = TextStyle(fontSize: 9, color: AppColors.textSecondary);
    final textScaler = MediaQuery.textScalerOf(context);
    final ruler = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    );
    var width = 0.0;
    for (final edge in [
      minY,
      maxY,
      minY.clamp(-999999.0, 0.0),
      maxY.clamp(0.0, 999999.0),
    ]) {
      ruler.text = TextSpan(text: _axisAmount(edge), style: style);
      ruler.layout();
      width = math.max(width, ruler.width);
    }
    ruler.dispose();
    return AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        minIncluded: false,
        maxIncluded: false,
        reservedSize: width.ceilToDouble() + 6,
        interval: interval,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          space: 4,
          child: Text(_axisAmount(value), style: style),
        ),
      ),
    );
  }

  static String _axisAmount(double value) {
    final amount = value.round();
    if (amount.abs() < 1000000) return formatCurrency(amount);
    final formatted = NumberFormat.compact(
      locale: 'id_ID',
    ).format(amount.abs());
    return '${amount < 0 ? '-' : ''}Rp $formatted';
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
