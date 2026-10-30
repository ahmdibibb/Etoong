import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../providers/stock_opname_provider.dart';
import '../../../models/stock_opname_session.dart';
import '../../../models/stock_opname_item.dart';
import '../../../utils/currency_formatter.dart';

class StockOpnameDetailScreen extends ConsumerStatefulWidget {
  final String sessionId;

  const StockOpnameDetailScreen({required this.sessionId, super.key});

  @override
  ConsumerState<StockOpnameDetailScreen> createState() =>
      _StockOpnameDetailScreenState();
}

class _StockOpnameDetailScreenState
    extends ConsumerState<StockOpnameDetailScreen> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, FocusNode> _focusNodes = {};

  @override
  void dispose() {
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    for (var focusNode in _focusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(
      stockOpnameSessionDetailProvider(widget.sessionId),
    );
    final itemsAsync = ref.watch(
      filteredStockOpnameItemsProvider(widget.sessionId),
    );
    final summaryAsync = ref.watch(
      stockOpnameSessionSummaryProvider(widget.sessionId),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Stok Opname'),
        actions: [
          sessionAsync.when(
            data: (session) {
              if (session.status == 'draft') {
                return IconButton(
                  icon: const Icon(Icons.play_arrow),
                  tooltip: 'Mulai Sesi',
                  onPressed: () => _startSession(session),
                );
              }
              return const SizedBox.shrink();
            },
            loading: () => const SizedBox.shrink(),
            error: (e, s) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: sessionAsync.when(
        data: (session) {
          return Column(
            children: [
              _buildSessionHeader(session, summaryAsync),
              if (session.isEditable) ...[
                _buildSearchAndFilter(),
                Expanded(
                  child: itemsAsync.when(
                    data: (items) {
                      if (items.isEmpty) {
                        return _buildEmptyState();
                      }
                      return _buildItemsList(items, session);
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(child: Text('Error: $error')),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: Center(
                    child: Text(
                      'Sesi belum dimulai atau sudah selesai',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ),
              ],
              if (session.isEditable)
                _buildBottomActions(session, summaryAsync),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Error: $error')),
      ),
    );
  }

  Widget _buildSessionHeader(
    StockOpnameSession session,
    AsyncValue<Map<String, dynamic>> summaryAsync,
  ) {
    final dateFormat = DateFormat('dd MMMM yyyy', 'id_ID');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dateFormat.format(session.sessionDate),
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              _buildStatusBadge(session),
            ],
          ),
          if (session.notes != null && session.notes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(session.notes!, style: Theme.of(context).textTheme.bodyMedium),
          ],
          const SizedBox(height: 16),
          summaryAsync.when(
            data: (summary) => _buildSummaryRow(summary),
            loading: () => const SizedBox.shrink(),
            error: (e, s) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(Map<String, dynamic> summary) {
    return Row(
      children: [
        Expanded(
          child: _buildSummaryItem(
            'Total Produk',
            '${summary['total_items']}',
            Icons.inventory_2,
          ),
        ),
        Expanded(
          child: _buildSummaryItem(
            'Sudah Dihitung',
            '${summary['counted_items']}/${summary['total_items']}',
            Icons.check_circle_outline,
          ),
        ),
        Expanded(
          child: _buildSummaryItem(
            'Ada Selisih',
            '${summary['items_with_discrepancy']}',
            Icons.warning_amber,
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildSearchAndFilter() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          TextField(
            decoration: InputDecoration(
              hintText: 'Cari produk...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onChanged: (value) {
              ref.read(stockOpnameSearchQueryProvider.notifier).setQuery(value);
            },
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('Semua', 'all'),
                const SizedBox(width: 8),
                _buildFilterChip('Belum Dihitung', 'uncounted'),
                const SizedBox(width: 8),
                _buildFilterChip('Sudah Dihitung', 'counted'),
                const SizedBox(width: 8),
                _buildFilterChip('Ada Selisih', 'discrepancy'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final currentFilter = ref.watch(stockOpnameFilterProvider);
    final isSelected = currentFilter == value;

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        ref.read(stockOpnameFilterProvider.notifier).setFilter(value);
      },
    );
  }

  Widget _buildItemsList(
    List<StockOpnameItem> items,
    StockOpnameSession session,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      itemBuilder: (context, index) {
        return _buildItemCard(items[index]);
      },
    );
  }

  Widget _buildItemCard(StockOpnameItem item) {
    final controller = _controllers.putIfAbsent(
      item.id,
      () => TextEditingController(text: item.physicalCount?.toString() ?? ''),
    );

    final focusNode = _focusNodes.putIfAbsent(item.id, () => FocusNode());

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Stok Sistem: ${CurrencyFormatter.formatNumber(item.systemStock)}',
                        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                if (item.isCounted)
                  Icon(Icons.check_circle, color: Colors.green[600], size: 20),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Jumlah Fisik',
                      hintText: 'Input hasil hitungan',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      suffixIcon: controller.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.save),
                              onPressed: () =>
                                  _saveCount(item, controller.text),
                            )
                          : null,
                    ),
                    onSubmitted: (value) => _saveCount(item, value),
                  ),
                ),
                const SizedBox(width: 12),
                if (item.isCounted) _buildDiscrepancyBadge(item),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscrepancyBadge(StockOpnameItem item) {
    final color = _parseColor(item.discrepancyColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            item.discrepancyLabel,
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('Selisih', style: TextStyle(color: color, fontSize: 10)),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(StockOpnameSession session) {
    final color = _parseColor(session.statusColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        session.statusLabel,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Color _parseColor(String hexColor) {
    final hex = hexColor.replaceAll('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  Widget _buildBottomActions(
    StockOpnameSession session,
    AsyncValue<Map<String, dynamic>> summaryAsync,
  ) {
    return summaryAsync.when(
      data: (summary) {
        final allCounted = summary['counted_items'] == summary['total_items'];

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
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _cancelSession(session),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Batalkan'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: allCounted
                      ? () => _reviewAndFinalize(session, summary)
                      : null,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Review & Finalisasi'),
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, s) => const SizedBox.shrink(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'Tidak ada produk ditemukan',
            style: TextStyle(color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Future<void> _startSession(StockOpnameSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mulai Sesi Stok Opname'),
        content: const Text(
          'Sistem akan mengambil snapshot stok semua produk saat ini. Lanjutkan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mulai'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final error = await ref
          .read(stockOpnameSessionsProvider.notifier)
          .startSession(widget.sessionId);

      if (error != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memulai sesi: $error')));
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Sesi berhasil dimulai')));
      }
    }
  }

  Future<void> _saveCount(StockOpnameItem item, String value) async {
    if (value.trim().isEmpty) return;

    final count = int.tryParse(value);
    if (count == null) return;

    final error = await ref
        .read(stockOpnameItemsProvider(widget.sessionId).notifier)
        .updatePhysicalCount(item.id, count);

    if (error != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan: $error')));
    }
  }

  Future<void> _cancelSession(StockOpnameSession session) async {
    final reasonController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan Sesi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Yakin ingin membatalkan sesi ini?'),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final error = await ref
          .read(stockOpnameSessionsProvider.notifier)
          .cancelSession(
            widget.sessionId,
            reason: reasonController.text.trim(),
          );

      if (error != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal membatalkan: $error')));
      } else if (mounted) {
        context.pop();
      }
    }

    reasonController.dispose();
  }

  Future<void> _reviewAndFinalize(
    StockOpnameSession session,
    Map<String, dynamic> summary,
  ) async {
    context.push('/stock-opname/${widget.sessionId}/review');
  }
}
