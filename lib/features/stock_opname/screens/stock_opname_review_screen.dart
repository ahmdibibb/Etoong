import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../providers/stock_opname_provider.dart';
import '../../../models/stock_opname_item.dart';
import '../../../utils/currency_formatter.dart';

class StockOpnameReviewScreen extends ConsumerStatefulWidget {
  final String sessionId;

  const StockOpnameReviewScreen({required this.sessionId, super.key});

  @override
  ConsumerState<StockOpnameReviewScreen> createState() =>
      _StockOpnameReviewScreenState();
}

class _StockOpnameReviewScreenState
    extends ConsumerState<StockOpnameReviewScreen> {
  bool _showOnlyDiscrepancy = true;
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(
      stockOpnameSessionSummaryProvider(widget.sessionId),
    );
    final itemsAsync = ref.watch(stockOpnameItemsProvider(widget.sessionId));

    return Scaffold(
      appBar: AppBar(title: const Text('Review Stok Opname')),
      body: Column(
        children: [
          summaryAsync.when(
            data: (summary) => _buildSummaryCard(summary),
            loading: () => const SizedBox.shrink(),
            error: (e, s) => const SizedBox.shrink(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Text('Tampilkan:'),
                const SizedBox(width: 16),
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text('Hanya Selisih'),
                        icon: Icon(Icons.warning_amber, size: 16),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('Semua'),
                        icon: Icon(Icons.list, size: 16),
                      ),
                    ],
                    selected: {_showOnlyDiscrepancy},
                    onSelectionChanged: (Set<bool> newSelection) {
                      setState(() {
                        _showOnlyDiscrepancy = newSelection.first;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: itemsAsync.when(
              data: (items) {
                var filtered = items.where((i) => i.isCounted).toList();
                if (_showOnlyDiscrepancy) {
                  filtered = filtered.where((i) => i.hasDiscrepancy).toList();
                }

                if (filtered.isEmpty) {
                  return _buildEmptyState();
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    return _buildItemCard(filtered[index]);
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('Error: $error')),
            ),
          ),
          _buildBottomActions(),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(Map<String, dynamic> summary) {
    final hasDiscrepancy = summary['items_with_discrepancy'] > 0;

    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ringkasan Stok Opname',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Divider(height: 24),
            _buildSummaryRow(
              'Total Produk Dihitung',
              '${summary['counted_items']} produk',
            ),
            const SizedBox(height: 8),
            _buildSummaryRow(
              'Produk dengan Selisih',
              '${summary['items_with_discrepancy']} produk',
              color: hasDiscrepancy ? Colors.orange[700] : Colors.green[700],
            ),
            if (hasDiscrepancy) ...[
              const Divider(height: 24),
              _buildSummaryRow(
                'Total Kelebihan Stok',
                '+${CurrencyFormatter.formatNumber(summary['total_surplus'])}',
                color: Colors.orange[700],
              ),
              const SizedBox(height: 8),
              _buildSummaryRow(
                'Total Kekurangan Stok',
                '-${CurrencyFormatter.formatNumber(summary['total_deficit'])}',
                color: Colors.red[700],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  Widget _buildItemCard(StockOpnameItem item) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.productName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _buildDiscrepancyBadge(item),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStockInfo(
                    'Stok Sistem',
                    item.systemStock,
                    Colors.grey[700]!,
                  ),
                ),
                const Icon(Icons.arrow_forward, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStockInfo(
                    'Hitungan Fisik',
                    item.physicalCount ?? 0,
                    item.discrepancyType == 'surplus'
                        ? Colors.orange[700]!
                        : item.discrepancyType == 'deficit'
                        ? Colors.red[700]!
                        : Colors.green[700]!,
                  ),
                ),
              ],
            ),
            if (item.notes != null && item.notes!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.note, size: 16, color: Colors.grey[600]),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.notes!,
                        style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStockInfo(String label, int value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        const SizedBox(height: 4),
        Text(
          CurrencyFormatter.formatNumber(value),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildDiscrepancyBadge(StockOpnameItem item) {
    final color = _parseColor(item.discrepancyColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        item.discrepancyLabel,
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Color _parseColor(String hexColor) {
    final hex = hexColor.replaceAll('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isProcessing ? null : _confirmFinalize,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          minimumSize: const Size.fromHeight(48),
        ),
        child: _isProcessing
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Finalisasi Stok Opname'),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline, size: 64, color: Colors.green[400]),
          const SizedBox(height: 16),
          Text(
            _showOnlyDiscrepancy
                ? 'Tidak ada selisih stok'
                : 'Semua produk sesuai',
            style: TextStyle(fontSize: 16, color: Colors.grey[700]),
          ),
          const SizedBox(height: 8),
          Text(
            'Stok fisik sesuai dengan sistem',
            style: TextStyle(fontSize: 14, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmFinalize() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finalisasi Stok Opname'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Setelah difinalisasi, stok sistem akan diperbarui mengikuti hitungan fisik.',
            ),
            SizedBox(height: 12),
            Text(
              'Proses ini tidak bisa dibatalkan.',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
            ),
            SizedBox(height: 12),
            Text('Lanjutkan?'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
            child: const Text('Ya, Finalisasi'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() {
        _isProcessing = true;
      });

      final error = await ref
          .read(stockOpnameSessionsProvider.notifier)
          .finalizeSession(widget.sessionId);

      if (mounted) {
        setState(() {
          _isProcessing = false;
        });

        if (error != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Gagal finalisasi: $error')));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Stok opname berhasil difinalisasi'),
              backgroundColor: Colors.green,
            ),
          );
          // Kembali ke list
          context.go('/stock-opname');
        }
      }
    }
  }
}
