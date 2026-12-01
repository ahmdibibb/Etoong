class BusinessOverviewDay {
  const BusinessOverviewDay({required this.date, required this.netSales});

  final DateTime date;
  final int netSales;

  factory BusinessOverviewDay.fromJson(Map<String, dynamic> json) {
    return BusinessOverviewDay(
      date:
          DateTime.tryParse(json['date']?.toString() ?? '') ??
          DateTime.now(),
      netSales: (json['net_sales'] as num?)?.toInt() ?? 0,
    );
  }
}

class BusinessOverviewTotals {
  const BusinessOverviewTotals({
    required this.netSalesToday,
    required this.transactionCountToday,
    required this.voidedCountToday,
    required this.voidedAmountToday,
    required this.netSalesRange,
    required this.openShiftCount,
    required this.staleOpenShiftCount,
    required this.lowStockCount,
  });

  final int netSalesToday;
  final int transactionCountToday;
  final int voidedCountToday;
  final int voidedAmountToday;
  final int netSalesRange;
  final int openShiftCount;
  final int staleOpenShiftCount;
  final int lowStockCount;

  static const empty = BusinessOverviewTotals(
    netSalesToday: 0,
    transactionCountToday: 0,
    voidedCountToday: 0,
    voidedAmountToday: 0,
    netSalesRange: 0,
    openShiftCount: 0,
    staleOpenShiftCount: 0,
    lowStockCount: 0,
  );

  factory BusinessOverviewTotals.fromJson(Map<String, dynamic> json) {
    return BusinessOverviewTotals(
      netSalesToday: (json['net_sales_today'] as num?)?.toInt() ?? 0,
      transactionCountToday:
          (json['transaction_count_today'] as num?)?.toInt() ?? 0,
      voidedCountToday: (json['voided_count_today'] as num?)?.toInt() ?? 0,
      voidedAmountToday: (json['voided_amount_today'] as num?)?.toInt() ?? 0,
      netSalesRange: (json['net_sales_range'] as num?)?.toInt() ?? 0,
      openShiftCount: (json['open_shift_count'] as num?)?.toInt() ?? 0,
      staleOpenShiftCount:
          (json['stale_open_shift_count'] as num?)?.toInt() ?? 0,
      lowStockCount: (json['low_stock_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class BusinessOverviewStore {
  const BusinessOverviewStore({
    required this.storeId,
    required this.name,
    required this.netSalesToday,
    required this.transactionCountToday,
    required this.voidedCountToday,
    required this.voidedAmountToday,
    required this.netSalesRange,
    required this.daily,
    required this.openShiftCount,
    required this.staleOpenShiftCount,
    required this.lowStockCount,
  });

  final String storeId;
  final String name;
  final int netSalesToday;
  final int transactionCountToday;
  final int voidedCountToday;
  final int voidedAmountToday;
  final int netSalesRange;
  final List<BusinessOverviewDay> daily;
  final int openShiftCount;
  final int staleOpenShiftCount;
  final int lowStockCount;

  factory BusinessOverviewStore.fromJson(Map<String, dynamic> json) {
    final rawDaily = json['daily'];
    return BusinessOverviewStore(
      storeId: json['store_id'] as String? ?? '',
      name: json['name'] as String? ?? 'Outlet',
      netSalesToday: (json['net_sales_today'] as num?)?.toInt() ?? 0,
      transactionCountToday:
          (json['transaction_count_today'] as num?)?.toInt() ?? 0,
      voidedCountToday: (json['voided_count_today'] as num?)?.toInt() ?? 0,
      voidedAmountToday: (json['voided_amount_today'] as num?)?.toInt() ?? 0,
      netSalesRange: (json['net_sales_range'] as num?)?.toInt() ?? 0,
      daily: rawDaily is List
          ? rawDaily
                .whereType<Map>()
                .map(
                  (e) =>
                      BusinessOverviewDay.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      openShiftCount: (json['open_shift_count'] as num?)?.toInt() ?? 0,
      staleOpenShiftCount:
          (json['stale_open_shift_count'] as num?)?.toInt() ?? 0,
      lowStockCount: (json['low_stock_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class BusinessOverview {
  const BusinessOverview({
    required this.generatedAt,
    required this.days,
    required this.totals,
    required this.stores,
  });

  final DateTime generatedAt;
  final int days;
  final BusinessOverviewTotals totals;
  final List<BusinessOverviewStore> stores;

  /// Menggabungkan deret penjualan bersih harian dari seluruh outlet.
  List<BusinessOverviewDay> get aggregatedDaily {
    if (stores.isEmpty) return const [];
    final byDate = <DateTime, int>{};
    for (final store in stores) {
      for (final point in store.daily) {
        final key = DateTime(point.date.year, point.date.month, point.date.day);
        byDate[key] = (byDate[key] ?? 0) + point.netSales;
      }
    }
    final dates = byDate.keys.toList()..sort();
    return [
      for (final date in dates)
        BusinessOverviewDay(date: date, netSales: byDate[date]!),
    ];
  }

  factory BusinessOverview.fromJson(Map<String, dynamic> json) {
    final totalsRaw = json['totals'];
    final storesRaw = json['stores'];
    return BusinessOverview(
      generatedAt:
          DateTime.tryParse(json['generated_at']?.toString() ?? '') ??
          DateTime.now(),
      days: (json['days'] as num?)?.toInt() ?? 7,
      totals: totalsRaw is Map
          ? BusinessOverviewTotals.fromJson(
              Map<String, dynamic>.from(totalsRaw),
            )
          : BusinessOverviewTotals.empty,
      stores: storesRaw is List
          ? storesRaw
                .whereType<Map>()
                .map(
                  (e) => BusinessOverviewStore.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
    );
  }
}
