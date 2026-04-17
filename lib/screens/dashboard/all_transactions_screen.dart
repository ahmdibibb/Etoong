import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart';
import '../../models/transaction.dart';
import '../../providers/transaction_provider.dart';
import '../../widgets/transaction_detail_sheet.dart';
import '../../widgets/transaction_tile.dart';

class AllTransactionsScreen extends ConsumerStatefulWidget {
  const AllTransactionsScreen({super.key});

  @override
  ConsumerState<AllTransactionsScreen> createState() =>
      _AllTransactionsScreenState();
}

class _AllTransactionsScreenState
    extends ConsumerState<AllTransactionsScreen> {
  DateTime? _startDate;
  DateTime? _endDate;
  String? _paymentFilter;

  @override
  void initState() {
    super.initState();
    _startDate = DateTime.now().subtract(const Duration(days: 30));
    _endDate = DateTime.now();
    _updateFilter();
  }

  void _updateFilter() {
    Future.microtask(() {
      if (!mounted) return;
      ref.read(transactionFilterProvider.notifier).update(
            TransactionFilterState(
              startDate: _startDate,
              endDate: _endDate,
              paymentMethod: _paymentFilter,
            ),
          );
    });
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : null,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppTheme.primary,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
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
    final dateFormat = DateFormat('dd MMM yyyy');

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Semua Transaksi'),
        backgroundColor: AppTheme.surface,
      ),
      body: Column(
        children: [
          // Filters
          Container(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            color: AppTheme.surface,
            child: Column(
              children: [
                // Date range
                InkWell(
                  onTap: _pickDateRange,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.border),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.date_range, size: 18, color: AppTheme.textSecondary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _startDate != null && _endDate != null
                                ? '${dateFormat.format(_startDate!)} - ${dateFormat.format(_endDate!)}'
                                : 'Pilih tanggal',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down, color: AppTheme.textMuted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Payment method filter
                Row(
                  children: [
                    _buildFilterChip('Semua', _paymentFilter == null, () {
                      setState(() => _paymentFilter = null);
                      _updateFilter();
                    }),
                    const SizedBox(width: 8),
                    _buildFilterChip('Cash', _paymentFilter == 'Cash', () {
                      setState(() => _paymentFilter = 'Cash');
                      _updateFilter();
                    }),
                    const SizedBox(width: 8),
                    _buildFilterChip('EDC', _paymentFilter == 'EDC', () {
                      setState(() => _paymentFilter = 'EDC');
                      _updateFilter();
                    }),
                  ],
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Transaction list
          Expanded(
            child: transactionsAsync.when(
              data: (transactions) {
                if (transactions.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long_outlined, size: 64, color: AppTheme.textMuted),
                        SizedBox(height: 12),
                        Text(
                          'Tidak ada transaksi',
                          style: TextStyle(color: AppTheme.textMuted, fontSize: 16),
                        ),
                      ],
                    ),
                  );
                }

                // Group by date
                final grouped = _groupByDate(transactions);

                return ListView.builder(
                  padding: const EdgeInsets.all(AppTheme.spacingMd),
                  itemCount: grouped.length,
                  itemBuilder: (context, index) {
                    final entry = grouped.entries.elementAt(index);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, top: 8),
                          child: Text(
                            entry.key,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: AppTheme.surface,
                            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: entry.value.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (context, i) {
                              return TransactionTile(
                                transaction: entry.value[i],
                                onTap: () => TransactionDetailSheet.show(
                                  context,
                                  entry.value[i],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : AppTheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: isSelected ? AppTheme.primary : AppTheme.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isSelected ? Colors.white : AppTheme.textPrimary,
          ),
        ),
      ),
    );
  }

  Map<String, List<Transaction>> _groupByDate(List<Transaction> transactions) {
    final dateFormat = DateFormat('dd MMMM yyyy');
    final Map<String, List<Transaction>> grouped = {};

    for (final tx in transactions) {
      final key = dateFormat.format(tx.createdAt.toLocal());
      grouped.putIfAbsent(key, () => []).add(tx);
    }

    return grouped;
  }
}
