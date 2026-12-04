import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/stock_opname_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../models/stock_opname_session.dart';
import '../../../models/stock_opname_item.dart';
import '../../../services/stock_opname_service.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';

/// Layar hitung stok opname.
///
/// Setiap simpan hitungan memanggil RPC `record_opname_count` dengan versi
/// item yang sedang dilihat, sehingga dua petugas tidak saling menimpa.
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

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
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
    final canCount = canWidget(ref, Perm.opnameCount);
    final canReview = canWidget(ref, Perm.opnameReview);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hitung Stok Opname'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(
                stockOpnameSessionDetailProvider(widget.sessionId),
              );
              ref.invalidate(stockOpnameItemsProvider(widget.sessionId));
            },
          ),
        ],
      ),
      body: SafeArea(
        child: sessionAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(userMessage(error)),
            ),
          ),
          data: (session) => Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isTablet
                    ? AppTheme.kMaxPageWidth
                    : double.infinity,
              ),
              child: Column(
                children: [
                  _buildHeader(session, summaryAsync),
                  if (session.canStart)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: canCount
                              ? () => _startSession(session)
                              : null,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Mulai Hitung'),
                        ),
                      ),
                    ),
                  if (session.canCount && canCount) ...[
                    _buildSearchAndFilter(),
                    Expanded(
                      child: itemsAsync.when(
                        data: (items) => items.isEmpty
                            ? const Center(
                                child: Text('Tidak ada produk untuk dihitung'),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  16,
                                ),
                                itemCount: items.length,
                                itemBuilder: (context, index) =>
                                    _buildItemCard(session, items[index]),
                              ),
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, _) =>
                            Center(child: Text(userMessage(error))),
                      ),
                    ),
                    if (canReview) _buildSubmitBar(session, summaryAsync),
                  ] else
                    Expanded(
                      child: _buildReadOnlyState(
                        session,
                        deniedCounting: session.canCount,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    StockOpnameSession session,
    AsyncValue<Map<String, dynamic>> summaryAsync,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  session.referenceNumber?.isNotEmpty == true
                      ? session.referenceNumber!
                      : AppDateFormat.dateLongId.format(session.sessionDate),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _buildStatusBadge(session),
            ],
          ),
          if (session.notes != null && session.notes!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              session.notes!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          summaryAsync.when(
            data: (summary) => Row(
              children: [
                Expanded(
                  child: _summaryItem(
                    'Total',
                    '${summary['total_items']}',
                    Icons.inventory_2_outlined,
                  ),
                ),
                Expanded(
                  child: _summaryItem(
                    'Dihitung',
                    '${summary['counted_items']}/${summary['total_items']}',
                    Icons.check_circle_outline,
                  ),
                ),
                Expanded(
                  child: _summaryItem(
                    'Selisih',
                    '${summary['items_with_discrepancy']}',
                    Icons.warning_amber_outlined,
                  ),
                ),
              ],
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppColors.textSecondary),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(StockOpnameSession session) {
    final color = _parseColor(session.statusColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        session.statusLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildSearchAndFilter() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          TextField(
            decoration: InputDecoration(
              hintText: 'Cari produk...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              isDense: true,
            ),
            onChanged: (value) => ref
                .read(stockOpnameSearchQueryProvider.notifier)
                .setQuery(value),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('Semua', 'all'),
                const SizedBox(width: 8),
                _buildFilterChip('Belum dihitung', 'uncounted'),
                const SizedBox(width: 8),
                _buildFilterChip('Sudah dihitung', 'counted'),
                const SizedBox(width: 8),
                _buildFilterChip('Ada selisih', 'discrepancy'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final current = ref.watch(stockOpnameFilterProvider);
    return ChoiceChip(
      label: Text(label),
      selected: current == value,
      onSelected: (_) =>
          ref.read(stockOpnameFilterProvider.notifier).setFilter(value),
    );
  }

  Widget _buildItemCard(StockOpnameSession session, StockOpnameItem item) {
    final controller = _controllers.putIfAbsent(
      item.id,
      () => TextEditingController(text: item.physicalCount?.toString() ?? ''),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                        ref
                                .watch(inactiveProductIdsProvider)
                                .contains(item.productId)
                            ? '${item.productName} (Nonaktif)'
                            : item.productName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Stok sistem: '
                        '${CurrencyFormatter.formatNumber(item.expected)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.isCounted)
                  const Icon(
                    Icons.check_circle,
                    size: 18,
                    color: AppColors.success,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Jumlah fisik',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (value) => _saveCount(session, item, value),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _saveCount(session, item, controller.text),
                  child: const Text('Simpan'),
                ),
              ],
            ),
            if (item.isCounted) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildDiscrepancyBadge(item),
                  if (item.varianceReason != null &&
                      item.varianceReason!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.varianceReason!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDiscrepancyBadge(StockOpnameItem item) {
    final color = _parseColor(item.discrepancyColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Selisih ${item.discrepancyLabel}',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildSubmitBar(
    StockOpnameSession session,
    AsyncValue<Map<String, dynamic>> summaryAsync,
  ) {
    final summary = summaryAsync.value;
    final uncounted = (summary?['uncounted_items'] as int?) ?? 0;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    context.push('/stock-opname/${session.id}/review'),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Review'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _submitForApproval(session, uncounted),
                icon: const Icon(Icons.send_outlined, size: 18),
                label: const Text('Ajukan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadOnlyState(
    StockOpnameSession session, {
    bool deniedCounting = false,
  }) {
    final message = deniedCounting
        ? 'Anda tidak memiliki izin menghitung stok opname. Minta pengguna '
              'berizin opname.count melanjutkan hitungan.'
        : session.isFinal
        ? 'Sesi sudah diposting. Stok telah disesuaikan lewat ledger.'
        : session.isCancelled
        ? 'Sesi dibatalkan'
              '${session.cancelReason == null ? '' : ': ${session.cancelReason}'}'
        : session.status == 'awaiting_approval'
        ? 'Menunggu persetujuan. Buka layar review untuk menyetujui atau memposting.'
        : 'Sesi belum dimulai.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.info_outline,
              size: 44,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (session.status == 'awaiting_approval') ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () =>
                    context.push('/stock-opname/${session.id}/review'),
                child: const Text('Buka Review'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _startSession(StockOpnameSession session) async {
    final error = await ref
        .read(stockOpnameSessionsProvider.notifier)
        .startSession(session.id);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    } else {
      showOutletChangeNotice(context, ref, 'stok opname');
    }
  }

  Future<void> _saveCount(
    StockOpnameSession session,
    StockOpnameItem item,
    String rawValue,
  ) async {
    final physical = int.tryParse(rawValue.trim());
    if (physical == null || physical < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan jumlah fisik yang valid')),
      );
      return;
    }

    final variance = physical - item.expected;
    String? varianceReason;

    if (variance != 0) {
      varianceReason = await _askVarianceReason(item, physical);
      if (varianceReason == null) return;
    }

    final error = await ref
        .read(stockOpnameItemsProvider(session.id).notifier)
        .recordCount(
          itemId: item.id,
          physicalCount: physical,
          expectedVersion: item.countVersion,
          varianceReason: varianceReason,
        );

    if (!mounted) return;
    if (error != null) {
      final conflict = StockOpnameService.isVersionConflict(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            conflict
                ? 'Hitungan item ini baru diubah petugas lain. Muat ulang lalu ulangi.'
                : error,
          ),
          backgroundColor: AppColors.error,
        ),
      );
      if (conflict) {
        ref.invalidate(stockOpnameItemsProvider(session.id));
      }
    } else {
      showOutletChangeNotice(context, ref, 'stok opname');
    }
  }

  Future<String?> _askVarianceReason(StockOpnameItem item, int physical) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Alasan selisih'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item.productName}: sistem ${item.expected}, fisik '
              '$physical (selisih ${physical - item.expected}).',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 2,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Contoh: rusak, hilang, salah input',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.of(context).pop(text.length < 3 ? null : text);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _submitForApproval(
    StockOpnameSession session,
    int uncounted,
  ) async {
    String? reason;
    var allowUncounted = false;

    if (uncounted > 0) {
      if (!canWidget(ref, Perm.opnameException)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Masih ada $uncounted item belum dihitung. Selesaikan dulu '
              'atau minta pengguna berizin pengecualian.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
      reason = await _askReason(
        title: 'Ajukan dengan item belum dihitung',
        hint: 'Alasan mengajukan tanpa menghitung semua item',
      );
      if (reason == null) return;
      allowUncounted = true;
    }

    final error = await ref
        .read(stockOpnameSessionsProvider.notifier)
        .submitForApproval(
          session.id,
          allowUncounted: allowUncounted,
          reason: reason,
        );

    if (!mounted) return;
    if (error == null) {
      showOutletChangeNotice(
        context,
        ref,
        'stok opname',
        fallbackMessage: 'Sesi diajukan untuk persetujuan',
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }

  Future<String?> _askReason({
    required String title,
    required String hint,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.of(context).pop(text.length < 3 ? null : text);
            },
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Color _parseColor(String hexColor) {
    final hex = hexColor.replaceAll('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }
}
