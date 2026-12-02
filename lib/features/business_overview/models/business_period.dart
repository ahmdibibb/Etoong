import '../../../models/financial_report.dart';

enum BusinessPeriod {
  daily('Harian', '7 hari terakhir', 7),
  weekly('Mingguan', '8 minggu terakhir', 8),
  monthly('Bulanan', '6 bulan terakhir', 6);

  const BusinessPeriod(this.label, this.trendLabel, this.bucketCount);

  final String label;
  final String trendLabel;
  final int bucketCount;

  DateTime startFor(DateTime day, {required bool trend}) {
    final monday = _date(day, 1 - day.weekday);
    return switch (this) {
      daily => _date(day, trend ? -6 : 0),
      weekly => _date(monday, trend ? -49 : 0),
      monthly => DateTime.utc(day.year, day.month - (trend ? 5 : 0)),
    };
  }

  List<({DateTime date, int netSales})> buckets(
    List<FinancialDailyRow> days,
    DateTime today,
  ) {
    final start = startFor(today, trend: true);
    final end = _date(today, 0);
    final amounts = <DateTime, int>{
      for (var i = 0; i < bucketCount; i++)
        switch (this) {
          BusinessPeriod.daily => _date(start, i),
          BusinessPeriod.weekly => _date(start, i * 7),
          BusinessPeriod.monthly => DateTime.utc(start.year, start.month + i),
        }: 0,
    };
    for (final point in days) {
      final date = _date(point.date, 0);
      if (date.isBefore(start) || date.isAfter(end)) continue;
      final bucket = startFor(date, trend: false);
      amounts[bucket] = this == daily
          ? point.netSales
          : amounts[bucket]! + point.netSales;
    }
    return [
      for (final entry in amounts.entries)
        (date: entry.key, netSales: entry.value),
    ];
  }

  static DateTime _date(DateTime day, int days) =>
      DateTime.utc(day.year, day.month, day.day + days);
}
