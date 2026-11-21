import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_theme.dart';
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

  static const Color _text900 = Color(0xFF111827); // text-gray-900
  static const Color _text500 = Color(0xFF6B7280); // text-gray-500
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
    final dateFormat = AppDateFormat.dateShortId;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/dashboard'),
        ),
        title: const Text('Semua Transaksi'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              // ─── FILTER ───
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (canViewReports)
                      OutlinedButton(
                        onPressed: _pickDateRange,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: Colors.white,
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today_outlined, size: 18),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _startDate != null && _endDate != null
                                    ? '${dateFormat.format(_startDate!)} - ${dateFormat.format(_endDate!)}'
                                    : 'Pilih tanggal',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.keyboard_arrow_down, size: 20),
                          ],
                        ),
                      )
                    else
                      const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Anda hanya melihat transaksi Anda hari ini',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _paymentChip('Semua', null),
                          _paymentChip(
                            PaymentMethods.tunaiLabel,
                            PaymentMethods.cashDb,
                          ),
                          _paymentChip('EDC', 'EDC'),
                          _paymentChip('Transfer', 'Transfer'),
                          const SizedBox(width: 4),
                          FilterChip(
                            label: const Text('Dibatalkan'),
                            avatar: const Icon(Icons.block, size: 16),
                            selected: _onlyVoided,
                            showCheckmark: false,
                            onSelected: (value) =>
                                setState(() => _onlyVoided = value),
                          ),
                        ],
                      ),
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
                        builder: (context, constraints) =>
                            SingleChildScrollView(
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
                                        style: TextStyle(
                                          color: _text500,
                                          fontSize: 16,
                                        ),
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
        ),
      ),
    );
  }

  Widget _paymentChip(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _paymentFilter == value,
        showCheckmark: false,
        onSelected: (_) {
          setState(() => _paymentFilter = value);
          _updateFilter();
        },
      ),
    );
  }

  Map<String, List<Transaction>> _groupByDate(List<Transaction> transactions) {
    final dateFormat = AppDateFormat.dateLongId;
    final Map<String, List<Transaction>> grouped = {};

    for (final tx in transactions) {
      final key = dateFormat.format(tx.createdAt.toLocal());
      grouped.putIfAbsent(key, () => []).add(tx);
    }

    return grouped;
  }
}
