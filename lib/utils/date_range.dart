/// Local-calendar date helpers so reports, dashboard, and rekap kas
/// all use the same half-open range: `[startOfDay, startOfNextDay)`.
library;

class DateRange {
  DateRange._();

  /// Jakarta = UTC+7 (Indonesia does not observe DST).
  static const Duration _jakartaOffset = Duration(hours: 7);

  /// Current wall-clock time in Asia/Jakarta regardless of device timezone.
  static DateTime nowJakarta() {
    final utcNow = DateTime.now().toUtc();
    return utcNow.add(_jakartaOffset);
  }


  static DateTime startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime startOfNextDay(DateTime date) =>
      startOfDay(date).add(const Duration(days: 1));

  /// `YYYY-MM-DD` in the device local calendar (never UTC-shifted).
  static String toDateString(DateTime date) {
    final local = startOfDay(date);
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool isToday(DateTime date) => isSameDay(date, DateTime.now());

  static bool containsDay(DateTime start, DateTime end, DateTime day) {
    final d = startOfDay(day);
    final s = startOfDay(start);
    final e = startOfDay(end);
    return !d.isBefore(s) && !d.isAfter(e);
  }
}
