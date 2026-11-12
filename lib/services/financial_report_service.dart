import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/financial_report.dart';
import '../utils/app_logger.dart';
import '../utils/date_range.dart';

/// Akses RPC laporan keuangan server-authoritative.
///
/// Semua angka uang dihitung di server (`get_financial_report`,
/// `get_financial_day_summary`, `get_shift_ledger_reconciliation`). Client
/// hanya memetakan JSON ke DTO; tidak ada penjumlahan ulang nominal.
class FinancialReportService {
  FinancialReportService({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  /// Laporan satu periode.
  ///
  /// [start] dan [end] adalah tanggal kalender Asia/Jakarta; server memakai
  /// rentang half-open `[start 00:00 WIB, end+1 00:00 WIB)`.
  Future<FinancialReport> fetchReport({
    required DateTime start,
    required DateTime end,
    ReportScope scope = ReportScope.store,
    String? storeId,
    String? registerId,
    String? shiftId,
    String? paymentMethod,
  }) async {
    try {
      final response = await _client.rpc(
        'get_financial_report',
        params: {
          'p_start_date': DateRange.toDateString(start),
          'p_end_date': DateRange.toDateString(end),
          'p_scope': scope.dbValue,
          'p_store_id': storeId,
          'p_register_id': registerId,
          'p_shift_id': shiftId,
          'p_payment_method': paymentMethod,
        },
      );
      return FinancialReport.fromJson(
        Map<String, dynamic>.from(response as Map),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching financial report',
        tag: 'FinancialReportService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Ringkasan satu hari untuk Rekap Kas.
  Future<FinancialReport> fetchDaySummary(DateTime date) async {
    try {
      final response = await _client.rpc(
        'get_financial_day_summary',
        params: {'p_date': DateRange.toDateString(date)},
      );
      final json = Map<String, dynamic>.from(response as Map);
      final day = DateTime.tryParse(json['date']?.toString() ?? '') ?? date;
      // RPC hari tunggal tidak mengirim `meta`, jadi dibentuk di sini dengan
      // nilai yang sudah pasti: satu hari, satu cabang, tanpa filter.
      return FinancialReport(
        meta: FinancialReportMeta(
          startDate: day,
          endDate: day,
          timezone: 'Asia/Jakarta',
          scope: ReportScope.store,
          storeIds: const [],
          storeNames: const [],
          registerId: null,
          shiftId: null,
          paymentMethod: null,
          expensesIncluded: true,
          days: 1,
          generatedAt: null,
        ),
        totals: FinancialReportTotals.fromJson(
          Map<String, dynamic>.from(json['totals'] as Map? ?? const {}),
        ),
        expenses: (json['expenses'] as List? ?? const [])
            .map(
              (row) => FinancialExpenseRow.fromJson(
                Map<String, dynamic>.from(row as Map),
              ),
            )
            .toList(growable: false),
        reconciliation: FinancialReconciliation.fromJson(
          Map<String, dynamic>.from(
            json['reconciliation'] as Map? ?? const {},
          ),
        ),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching financial day summary',
        tag: 'FinancialReportService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Rekonsiliasi satu shift: ledger vs snapshot `cash_shifts`.
  Future<FinancialShiftReconciliation> fetchShiftReconciliation(
    String shiftId,
  ) async {
    try {
      final response = await _client.rpc(
        'get_shift_ledger_reconciliation',
        params: {'p_shift_id': shiftId},
      );
      return FinancialShiftReconciliation.fromJson(
        Map<String, dynamic>.from(response as Map),
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching shift reconciliation',
        tag: 'FinancialReportService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
