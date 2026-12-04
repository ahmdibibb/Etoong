import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/stock_opname_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../models/stock_opname_item.dart';
import '../../../models/stock_opname_session.dart';
import '../../../services/stock_opname_service.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';

/// Review & persetujuan stok opname.
///
/// Tombol yang tampil mengikuti izin: review (minta hitung ulang / batalkan),
/// approve (setujui / tolak), post (posting penyesuaian stok).
class StockOpnameReviewScreen extends ConsumerStatefulWidget {
  final String sessionId;

  const StockOpnameReviewScreen({required this.sessionId, super.key});

  @override
  ConsumerState<StockOpnameReviewScreen> createState() =>
      _StockOpnameReviewScreenState();
}

class _StockOpnameReviewScreenState
    extends ConsumerState<StockOpnameReviewScreen> {
  /// Kunci posting dibentuk sekali per layar agar retry tidak menggandakan
  /// mutasi stok.
  final String _postIdempotencyKey = StockOpnameService.newPostKey();

  bool _showOnlyDiscrepancy = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(
      stockOpnameSessionDetailProvider(widget.sessionId),
    );
    final summaryAsync = ref.watch(
      stockOpnameSessionSummaryProvider(widget.sessionId),
    );
    final itemsAsync = ref.watch(stockOpnameItemsProvider(widget.sessionId));

    return Scaffold(
      appBar: AppBar(title: const Text('Review Stok Opname')),
      body: SafeArea(
        child: sessionAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text(userMessage(error))),
          data: (session) => Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isTablet
                    ? AppTheme.kMaxPageWidth
                    : double.infinity,
              ),
              child: Column(
                children: [
                  summaryAsync.when(
                    data: (summary) => _buildSummaryCard(session, summary),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Text('Tampilkan:'),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: true,
                                label: Text('Selisih'),
                                icon: Icon(Icons.warning_amber, size: 16),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text('Semua'),
                                icon: Icon(Icons.list, size: 16),
                              ),
                            ],
                            selected: {_showOnlyDiscrepancy},
                            onSelectionChanged: (selection) => setState(
                              () => _showOnlyDiscrepancy = selection.first,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: itemsAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) =>
                          Center(child: Text(userMessage(error))),
                      data: (items) {
                        var filtered = items.where((i) => i.isCounted).toList();
                        if (_showOnlyDiscrepancy) {
                          filtered = filtered
                              .where((i) => i.hasDiscrepancy)
                              .toList();
                        }
                        if (filtered.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _showOnlyDiscrepancy
                                    ? 'Tidak ada selisih pada sesi ini'
                                    : 'Belum ada item dihitung',
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) =>
                              _buildItemCard(filtered[index]),
                        );
                      },
                    ),
                  ),
                  _buildActions(session),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    StockOpnameSession session,
    Map<String, dynamic> summary,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                session.statusLabel,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          _summaryRow(
            'Produk dihitung',
            '${summary['counted_items']} / ${summary['total_items']}',
          ),
          const SizedBox(height: 6),
          _summaryRow(
            'Item berselisih',
            '${summary['items_with_discrepancy']}',
          ),
          const SizedBox(height: 6),
          _summaryRow('Total surplus', '+${summary['total_surplus']} unit'),
          const SizedBox(height: 6),
          _summaryRow('Total defisit', '-${summary['total_deficit']} unit'),
          const SizedBox(height: 6),
          _summaryRow(
            'Nilai selisih',
            CurrencyFormatter.format((summary['variance_value'] as int?) ?? 0),
          ),
          if (session.recountReason != null) ...[
            const SizedBox(height: 10),
            Text(
              'Diminta hitung ulang: ${session.recountReason}',
              style: const TextStyle(fontSize: 12, color: AppColors.warning),
            ),
          ],
          if (session.rejectionReason != null) ...[
            const SizedBox(height: 10),
            Text(
              'Ditolak: ${session.rejectionReason}',
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildItemCard(StockOpnameItem item) {
    final color = item.signedVariance == 0
        ? AppColors.success
        : (item.signedVariance > 0 ? AppColors.warning : AppColors.error);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ref.watch(inactiveProductIdsProvider).contains(item.productId)
                      ? '${item.productName} (Nonaktif)'
                      : item.productName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  'Sistem ${item.expected} → fisik ${item.physicalCount}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (item.varianceReason != null &&
                    item.varianceReason!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.varianceReason!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                item.discrepancyLabel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              if (item.varianceValue != null && item.varianceValue != 0)
                Text(
                  CurrencyFormatter.format(item.varianceValue!),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActions(StockOpnameSession session) {
    final canReview = canWidget(ref, Perm.opnameReview);
    final canApprove = canWidget(ref, Perm.opnameApprove);
    final canPost = canWidget(ref, Perm.opnamePost);

    final buttons = <Widget>[];

    if (session.canCancel && canReview) {
      buttons.add(
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _cancel(session),
          icon: const Icon(Icons.close, size: 16),
          label: const Text('Batalkan'),
        ),
      );
    }

    if (session.canSubmit && canReview) {
      buttons.add(
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _requestRecount(session),
          icon: const Icon(Icons.restart_alt, size: 16),
          label: const Text('Hitung ulang'),
        ),
      );
    }

    if (session.canApprove && canApprove) {
      buttons.add(
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _reject(session),
          icon: const Icon(Icons.thumb_down_outlined, size: 16),
          label: const Text('Tolak'),
        ),
      );
      buttons.add(
        FilledButton.icon(
          onPressed: _busy ? null : () => _approve(session),
          icon: const Icon(Icons.verified_outlined, size: 16),
          label: const Text('Setujui'),
        ),
      );
    }

    if (session.status == 'awaiting_approval' &&
        session.approvedAt != null &&
        canPost) {
      buttons.add(
        FilledButton.icon(
          onPressed: _busy ? null : () => _post(session),
          icon: const Icon(Icons.publish_outlined, size: 16),
          label: const Text('Posting Stok'),
        ),
      );
    }

    if (buttons.isEmpty) {
      return const SizedBox(height: 8);
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        ),
      ),
    );
  }

  Future<void> _run(
    Future<String?> Function() action,
    String successText,
  ) async {
    setState(() => _busy = true);
    final error = await action();
    if (!mounted) return;
    setState(() => _busy = false);

    if (error == null) {
      showOutletChangeNotice(
        context,
        ref,
        'stok opname',
        fallbackMessage: successText,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _requestRecount(StockOpnameSession session) async {
    final reason = await _askReason(
      title: 'Minta Hitung Ulang',
      hint: 'Alasan hitung ulang',
    );
    if (reason == null) return;
    await _run(
      () => ref
          .read(stockOpnameSessionsProvider.notifier)
          .requestRecount(session.id, reason),
      'Sesi dikembalikan untuk hitung ulang',
    );
  }

  Future<void> _approve(StockOpnameSession session) async {
    await _run(
      () => ref.read(stockOpnameSessionsProvider.notifier).approve(session.id),
      'Sesi disetujui, siap diposting',
    );
  }

  Future<void> _reject(StockOpnameSession session) async {
    final reason = await _askReason(
      title: 'Tolak Sesi',
      hint: 'Alasan penolakan',
    );
    if (reason == null) return;
    await _run(
      () => ref
          .read(stockOpnameSessionsProvider.notifier)
          .reject(session.id, reason),
      'Sesi ditolak dan dikembalikan untuk hitung ulang',
    );
  }

  Future<void> _post(StockOpnameSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Posting Penyesuaian Stok'),
        content: const Text(
          'Stok produk akan disesuaikan sebesar selisih hitungan dan '
          'tercatat di ledger. Transaksi setelah hitung tidak terpengaruh.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Posting'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _run(
      () => ref
          .read(stockOpnameSessionsProvider.notifier)
          .post(session.id, idempotencyKey: _postIdempotencyKey),
      'Stok berhasil disesuaikan',
    );
  }

  Future<void> _cancel(StockOpnameSession session) async {
    final reason = await _askReason(
      title: 'Batalkan Sesi',
      hint: 'Alasan pembatalan sesi',
    );
    if (reason == null) return;
    await _run(
      () => ref
          .read(stockOpnameSessionsProvider.notifier)
          .cancelSession(session.id, reason: reason),
      'Sesi dibatalkan',
    );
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
}
