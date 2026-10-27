/// Local-calendar date helpers so reports, dashboard, and rekap kas
/// all use the same half-open range: `[startOfDay, startOfNextDay)`.
///
/// Single source of truth for "now in Jakarta" (UTC+7, no DST).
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

  /// Convert any DateTime (UTC or other timezone) to Asia/Jakarta wall-clock time.
  static DateTime toJakarta(DateTime date) {
    return date.toUtc().add(_jakartaOffset);
  }

  /// Today in Jakarta as a midnight DateTime.
  static DateTime todayJakarta() => startOfDay(nowJakarta());

  static DateTime startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime startOfNextDay(DateTime date) =>
      startOfDay(date).add(const Duration(days: 1));

  /// `YYYY-MM-DD` in Jakarta calendar (never UTC-shifted).
  static String toDateString(DateTime date) {
    final local = startOfDay(date);
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Compare two dates by Jakarta calendar day.
  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Is [date] today in Jakarta?
  static bool isToday(DateTime date) => isSameDay(date, nowJakarta());

  static bool containsDay(DateTime start, DateTime end, DateTime day) {
    final d = startOfDay(day);
    final s = startOfDay(start);
    final e = startOfDay(end);
    return !d.isBefore(s) && !d.isAfter(e);
  }
}
