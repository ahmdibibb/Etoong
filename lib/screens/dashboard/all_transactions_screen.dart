import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/permissions.dart';
import '../../models/transaction.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/transaction_provider.dart';
import '../reports/widgets/custom_date_picker.dart';
import 'widgets/transaction_detail_sheet.dart';
import 'widgets/transaction_tile.dart';
import '../../config/app_constants.dart';
import '../../utils/app_error_message.dart';
import '../../utils/date_format.dart';

class AllTransactionsScreen extends ConsumerStatefulWidget {
  const AllTransactionsScreen({super.key});

  @override
  ConsumerState<AllTransactionsScreen> createState() =>
      _AllTransactionsScreenState();
}

class _AllTransactionsScreenState extends ConsumerState<AllTransactionsScreen> {
  DateTime? _startDate;
  DateTime? _endDate;
  String? _paymentFilter;

  /// Filter status hanya memilah daftar yang sudah dimuat. Tidak ada query
  /// tambahan, jadi tidak ada angka total yang ikut berubah.
  bool _onlyVoided = false;

  // Exact mockup colors
  static const Color _bg = Colors.white;
  static const Color _text900 = Color(0xFF111827); // text-gray-900
  static const Color _text700 = Color(0xFF374151); // text-gray-700
  static const Color _text500 = Color(0xFF6B7280); // text-gray-500
  static const Color _borderLight = Color(0xFFE5E7EB); // gray-200 / e5e7eb
  static const Color _groupBg = Color(0xFFF4F4F4);
  static const Color _groupBorder = Color(0xFFE5E5E5);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = now;
    _endDate = now;
    _updateFilter();
    ref.listenManual<bool>(canProvider(Perm.reportsView), (_, canViewReports) {
      final current = DateTime.now();
      _startDate = canViewReports
          ? current.subtract(const Duration(days: 30))
          : current;
      _endDate = current;
      _updateFilter();
    }, fireImmediately: true);
  }

  void _updateFilter() {
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(transactionFilterProvider.notifier)
          .update(
            TransactionFilterState(
              startDate: _startDate,
              endDate: _endDate,
              paymentMethod: _paymentFilter,
            ),
          );
    });
  }

  Future<void> _pickDateRange() async {
    final picked = await showDialog<DateTimeRange>(
      context: context,
      builder: (context) {
        return ModernDateRangePicker(
          initialStartDate: _startDate ?? DateTime.now(),
          initialEndDate: _endDate ?? DateTime.now(),
        );
      },
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _updateFilter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(filteredTransactionsProvider);
    final canViewReports = ref.watch(canProvider(Perm.reportsView));
    final dateFormat = AppDateFormat.dateShort;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Semua Transaksi',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _text900,
          ),
        ),
        centerTitle: true,
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: _text900),
      ),
      body: Column(
        children: [
          // ─── FILTERS ───
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                if (canViewReports)
                  GestureDetector(
                    onTap: _pickDateRange,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: _borderLight),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              _startDate != null && _endDate != null
                                  ? '${dateFormat.format(_startDate!)} - ${dateFormat.format(_endDate!)}'
                                  : 'Pilih tanggal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: _text700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.keyboard_arrow_down,
                            size: 20,
                            color: Color(0xFF9CA3AF),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 18, color: _text500),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Anda hanya melihat transaksi Anda hari ini',
                          style: TextStyle(fontSize: 14, color: _text700),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                // Payment Method Pill Tabs
                Row(
                  children: [
                    Expanded(
                      child: _buildPillFilter(
                        'Semua',
                        _paymentFilter == null,
                        () {
                          setState(() => _paymentFilter = null);
                          _updateFilter();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildPillFilter(
                        PaymentMethods.tunaiLabel,
                        _paymentFilter == PaymentMethods.cashDb,
                        () {
                          setState(
                            () => _paymentFilter = PaymentMethods.cashDb,
                          );
                          _updateFilter();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildPillFilter(
                        'EDC',
                        _paymentFilter == 'EDC',
                        () {
                          setState(() => _paymentFilter = 'EDC');
                          _updateFilter();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildPillFilter(
                        'Transfer',
                        _paymentFilter == 'Transfer',
                        () {
                          setState(() => _paymentFilter = 'Transfer');
                          _updateFilter();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildPillFilter(
                        'Semua',
                        !_onlyVoided,
                        () => setState(() => _onlyVoided = false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildPillFilter(
                        'Dibatalkan',
                        _onlyVoided,
                        () => setState(() => _onlyVoided = true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // ─── TRANSACTION LIST ───
          Expanded(
            child: transactionsAsync.when(
              data: (allTransactions) {
                final transactions = _onlyVoided
                    ? allTransactions.where((t) => t.isVoided).toList()
                    : allTransactions;
                if (transactions.isEmpty) {
                  return LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                size: 64,
                                color: _text500,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'Tidak ada transaksi',
                                style: TextStyle(color: _text500, fontSize: 16),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                final grouped = _groupByDate(transactions);

                return ListView.builder(
                  itemCount: grouped.length,
                  itemBuilder: (context, index) {
                    final entry = grouped.entries.elementAt(index);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Group Header
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          decoration: const BoxDecoration(
                            color: _groupBg,
                            border: Border.symmetric(
                              horizontal: BorderSide(color: _groupBorder),
                            ),
                          ),
                          child: Text(
                            entry.key,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _text900,
                            ),
                          ),
                        ),
                        // Items
                        ...entry.value.asMap().entries.map((itemEntry) {
                          final i = itemEntry.key;
                          final tx = itemEntry.value;
                          final isLast = i == entry.value.length - 1;

                          return GestureDetector(
                            onTap: () =>
                                TransactionDetailSheet.show(context, tx),
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border(
                                  bottom: BorderSide(
                                    color: isLast
                                        ? Colors.transparent
                                        : _groupBorder,
                                  ),
                                ),
                              ),
                              child: TransactionTile(
                                transaction: tx,
                                isCard: false,
                              ),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(color: _text900),
              ),
              error: (e, _) => Center(child: Text(userMessage(e))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillFilter(String label, bool isActive, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: isActive ? Colors.black : _borderLight),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: isActive ? Colors.black : _text500,
          ),
        ),
      ),
    );
  }

  Map<String, List<Transaction>> _groupByDate(List<Transaction> transactions) {
    final dateFormat = AppDateFormat.dateLong;
    final Map<String, List<Transaction>> grouped = {};

    for (final tx in transactions) {
      final key = dateFormat.format(tx.createdAt.toLocal());
      grouped.putIfAbsent(key, () => []).add(tx);
    }

    return grouped;
  }
}
