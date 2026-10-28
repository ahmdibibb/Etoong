import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/utils/date_range.dart';

void main() {
  group('DateRange.nowJakarta()', () {
    test('returns UTC+7 offset from UTC now', () {
      final jakartaNow = DateRange.nowJakarta();
      final utcNow = DateTime.now().toUtc();

      // Jakarta hour should be (utcHour + 7) mod 24
      final expectedHour = (utcNow.hour + 7) % 24;
      expect(jakartaNow.hour, equals(expectedHour));
    });

    test('is consistent across calls', () {
      final a = DateRange.nowJakarta();
      final b = DateRange.nowJakarta();
      // Calls made within the same test should be within 1 second
      expect(b.difference(a).inSeconds, lessThanOrEqualTo(1));
    });
  });

  group('DateRange.toJakarta()', () {
    test('converts UTC time to UTC+7 wall clock', () {
      final utcTime = DateTime.utc(2026, 10, 25, 10, 0);
      final jakartaTime = DateRange.toJakarta(utcTime);
      expect(jakartaTime.year, equals(2026));
      expect(jakartaTime.month, equals(10));
      expect(jakartaTime.day, equals(25));
      expect(jakartaTime.hour, equals(17));
    });

    test('crosses midnight boundary correctly when UTC is late', () {
      // 18:00 UTC = 01:00 next day in Jakarta (+7 hours)
      final utcLate = DateTime.utc(2026, 10, 25, 18, 0);
      final jakartaNextDay = DateRange.toJakarta(utcLate);
      expect(jakartaNextDay.year, equals(2026));
      expect(jakartaNextDay.month, equals(10));
      expect(jakartaNextDay.day, equals(26));
      expect(jakartaNextDay.hour, equals(1));
    });
  });

  group('DateRange.isToday()', () {
    test('now Jakarta is today', () {
      expect(DateRange.isToday(DateRange.nowJakarta()), isTrue);
    });

    test('yesterday is not today', () {
      final yesterday = DateRange.nowJakarta().subtract(
        const Duration(days: 1),
      );
      expect(DateRange.isToday(yesterday), isFalse);
    });

    test('tomorrow is not today', () {
      final tomorrow = DateRange.nowJakarta().add(const Duration(days: 1));
      expect(DateRange.isToday(tomorrow), isFalse);
    });
  });

  group('Midnight boundary (Jakarta)', () {
    test('23:59 Jakarta is same day as 23:00 Jakarta', () {
      final base = DateTime(2026, 10, 25, 23, 0); // 23:00
      final late = DateTime(2026, 10, 25, 23, 59); // 23:59
      expect(DateRange.isSameDay(base, late), isTrue);
    });

    test('23:59 Jakarta and 00:01 next day are different days', () {
      final beforeMidnight = DateTime(2026, 10, 25, 23, 59);
      final afterMidnight = DateTime(2026, 10, 26, 0, 1);
      expect(DateRange.isSameDay(beforeMidnight, afterMidnight), isFalse);
    });

    test('startOfDay for 23:59 is same as startOfDay for 00:01 same date', () {
      final lateNight = DateTime(2026, 10, 25, 23, 59, 59);
      final earlyMorning = DateTime(2026, 10, 25, 0, 1, 0);

      expect(
        DateRange.startOfDay(lateNight),
        equals(DateRange.startOfDay(earlyMorning)),
      );
    });

    test('startOfNextDay crosses midnight boundary correctly', () {
      final oct25 = DateTime(2026, 10, 25, 23, 59);
      final startOfOct26 = DateRange.startOfNextDay(oct25);

      expect(startOfOct26.year, equals(2026));
      expect(startOfOct26.month, equals(10));
      expect(startOfOct26.day, equals(26));
      expect(startOfOct26.hour, equals(0));
      expect(startOfOct26.minute, equals(0));
    });
  });

  group('DateRange.todayJakarta()', () {
    test('returns midnight of current Jakarta day', () {
      final today = DateRange.todayJakarta();
      expect(today.hour, equals(0));
      expect(today.minute, equals(0));
      expect(today.second, equals(0));
    });
  });

  group('DateRange.toDateString()', () {
    test('formats correctly', () {
      final date = DateTime(2026, 1, 5, 15, 30);
      expect(DateRange.toDateString(date), equals('2026-01-05'));
    });

    test('23:59 produces same date string as 00:01 of same day', () {
      final late = DateTime(2026, 10, 25, 23, 59);
      final early = DateTime(2026, 10, 25, 0, 1);
      expect(
        DateRange.toDateString(late),
        equals(DateRange.toDateString(early)),
      );
    });
  });

  group('DateRange.containsDay()', () {
    test('day within range returns true', () {
      final start = DateTime(2026, 10, 20);
      final end = DateTime(2026, 10, 25);
      final day = DateTime(2026, 10, 22, 15, 30);
      expect(DateRange.containsDay(start, end, day), isTrue);
    });

    test('day outside range returns false', () {
      final start = DateTime(2026, 10, 20);
      final end = DateTime(2026, 10, 25);
      final day = DateTime(2026, 10, 26);
      expect(DateRange.containsDay(start, end, day), isFalse);
    });

    test('boundary days are inclusive', () {
      final start = DateTime(2026, 10, 20);
      final end = DateTime(2026, 10, 25);
      expect(DateRange.containsDay(start, end, start), isTrue);
      expect(DateRange.containsDay(start, end, end), isTrue);
    });
  });
}
