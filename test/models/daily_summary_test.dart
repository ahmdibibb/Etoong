import 'package:flutter_test/flutter_test.dart';
import 'package:kopras/features/rekap_kas/models/daily_summary.dart';
import 'package:kopras/features/rekap_kas/models/daily_expense.dart';
import 'package:kopras/utils/date_range.dart';

void main() {
  group('DailySummary — net profit', () {
    test('positive when income exceeds expenses', () {
      final s = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 500000,
        totalExpenses: 100000,
        netProfit: 500000 - 100000,
        transactionCount: 5,
        expenses: const [],
      );
      expect(s.netProfit, equals(400000));
    });

    test('zero when income equals expenses', () {
      final s = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 200000,
        totalExpenses: 200000,
        netProfit: 0,
        transactionCount: 3,
        expenses: const [],
      );
      expect(s.netProfit, equals(0));
    });

    test('can be negative when expenses exceed income', () {
      final s = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 50000,
        totalExpenses: 150000,
        netProfit: 50000 - 150000,
        transactionCount: 1,
        expenses: const [],
      );
      expect(s.netProfit, isNegative);
      expect(s.netProfit, equals(-100000));
    });
  });

  group('DailySummary — isToday / isLocked', () {
    test('today Jakarta date is not locked', () {
      final today = DateRange.nowJakarta();
      final s = DailySummary(
        date: today,
        totalIncome: 0,
        totalExpenses: 0,
        netProfit: 0,
        transactionCount: 0,
        expenses: const [],
      );
      expect(s.isToday, isTrue);
      expect(s.isLocked, isFalse);
    });

    test('yesterday is locked', () {
      final yesterday = DateRange.nowJakarta().subtract(
        const Duration(days: 1),
      );
      final s = DailySummary(
        date: yesterday,
        totalIncome: 100000,
        totalExpenses: 50000,
        netProfit: 50000,
        transactionCount: 2,
        expenses: const [],
      );
      expect(s.isToday, isFalse);
      expect(s.isLocked, isTrue);
    });

    test('date far in the past is locked', () {
      final s = DailySummary(
        date: DateTime(2024, 1, 1),
        totalIncome: 100000,
        totalExpenses: 0,
        netProfit: 100000,
        transactionCount: 1,
        expenses: const [],
      );
      expect(s.isLocked, isTrue);
    });
  });

  group('DailySummary — fromAggregateJson', () {
    test('parses all fields including discount and tax', () {
      final json = {
        'date': '2026-10-25',
        'total_income': 500000,
        'total_discount': 25000,
        'total_tax': 50000,
        'gross_income': 525000,
        'total_expenses': 100000,
        'net_profit': 425000,
        'transaction_count': 10,
      };

      final s = DailySummary.fromAggregateJson(json);
      expect(s.totalIncome, equals(500000));
      expect(s.totalDiscount, equals(25000));
      expect(s.totalTax, equals(50000));
      expect(s.grossIncome, equals(525000));
      expect(s.totalExpenses, equals(100000));
      expect(s.netProfit, equals(425000));
      expect(s.transactionCount, equals(10));
      expect(s.expenses, isEmpty);
    });

    test('defaults discount, tax, grossIncome to 0 when absent', () {
      final json = {
        'date': '2026-10-25',
        'total_income': 100000,
        'total_expenses': 20000,
        'net_profit': 80000,
        'transaction_count': 3,
      };

      final s = DailySummary.fromAggregateJson(json);
      expect(s.totalDiscount, equals(0));
      expect(s.totalTax, equals(0));
      expect(s.grossIncome, equals(0));
    });
  });

  group('DailySummary — expensesByCategory', () {
    test('groups expenses correctly', () {
      final expenses = [
        DailyExpense(
          id: '1',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-a',
          categoryName: 'Bahan Baku',
          amount: 50000,
          createdAt: DateTime(2026, 10, 25),
        ),
        DailyExpense(
          id: '2',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-b',
          categoryName: 'Listrik',
          amount: 100000,
          createdAt: DateTime(2026, 10, 25),
        ),
        DailyExpense(
          id: '3',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-a',
          categoryName: 'Bahan Baku',
          amount: 75000,
          createdAt: DateTime(2026, 10, 25),
        ),
      ];

      final s = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 500000,
        totalExpenses: 225000,
        netProfit: 275000,
        transactionCount: 5,
        expenses: expenses,
      );

      final grouped = s.expensesByCategory;
      expect(grouped.keys.length, equals(2));
      expect(grouped['Bahan Baku']!.length, equals(2));
      expect(grouped['Listrik']!.length, equals(1));
    });

    test('null categoryName falls back to "Lain-lain"', () {
      final expenses = [
        DailyExpense(
          id: '1',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-x',
          categoryName: null,
          amount: 10000,
          createdAt: DateTime(2026, 10, 25),
        ),
      ];

      final s = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 0,
        totalExpenses: 10000,
        netProfit: -10000,
        transactionCount: 0,
        expenses: expenses,
      );

      expect(s.expensesByCategory.containsKey('Lain-lain'), isTrue);
    });
  });

  group('DailySummary — getTotalForCategory', () {
    test('sums amounts for a given category', () {
      final expenses = [
        DailyExpense(
          id: '1',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-a',
          categoryName: 'Bahan Baku',
          amount: 50000,
          createdAt: DateTime(2026, 10, 25),
        ),
        DailyExpense(
          id: '2',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-a',
          categoryName: 'Bahan Baku',
          amount: 30000,
          createdAt: DateTime(2026, 10, 25),
        ),
        DailyExpense(
          id: '3',
          expenseDate: DateTime(2026, 10, 25),
          categoryId: 'cat-b',
          categoryName: 'Listrik',
          amount: 100000,
          createdAt: DateTime(2026, 10, 25),
        ),
      ];

      final s = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 500000,
        totalExpenses: 180000,
        netProfit: 320000,
        transactionCount: 5,
        expenses: expenses,
      );

      expect(s.getTotalForCategory('Bahan Baku'), equals(80000));
      expect(s.getTotalForCategory('Listrik'), equals(100000));
      expect(s.getTotalForCategory('Tidak Ada'), equals(0));
    });
  });

  group('DailySummary — copyWith', () {
    test('creates a copy with updated fields', () {
      final original = DailySummary(
        date: DateTime(2026, 10, 25),
        totalIncome: 100000,
        totalExpenses: 50000,
        netProfit: 50000,
        transactionCount: 5,
        expenses: const [],
      );

      final updated = original.copyWith(
        totalIncome: 200000,
        netProfit: 150000,
      );

      expect(updated.totalIncome, equals(200000));
      expect(updated.netProfit, equals(150000));
      expect(updated.totalExpenses, equals(50000));
      expect(updated.transactionCount, equals(5));
    });
  });
}
