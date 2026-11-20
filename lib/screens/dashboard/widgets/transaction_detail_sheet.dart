import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/transaction.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/receipt_service.dart';
import '../../../config/app_constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../features/pin/providers/pin_providers.dart';
import '../../../features/pin/widgets/pin_pad.dart';
import 'package:intl/intl.dart';

class VoidPinPrompt extends ConsumerStatefulWidget {
  final VoidCallback onVerified;

  const VoidPinPrompt({super.key, required this.onVerified});

  @override
  ConsumerState<VoidPinPrompt> createState() => _VoidPinPromptState();
}

class _VoidPinPromptState extends ConsumerState<VoidPinPrompt> {
  bool _isLoading = false;
  String? _message;

  Future<void> _verify(String pin) async {
    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final result = await ref
          .read(pinRepositoryProvider)
          .verify(pin, purpose: 'void_transaction');
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (result.ok) {
        widget.onVerified();
      } else {
        setState(() => _message = result.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _message = 'Gagal memverifikasi PIN. Periksa koneksi lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Masukkan PIN Anda untuk membatalkan transaksi.',
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        PinPad(
          isLoading: _isLoading,
          statusMessage: _message,
          onStatusShown: () => setState(() => _message = null),
          onPinSubmitted: _verify,
        ),
      ],
    );
  }
}

/// Shows a detailed bottom sheet for a completed transaction,
/// with full item breakdown and a reprint button.
class TransactionDetailSheet extends ConsumerWidget {
  final Transaction transaction;

  const TransactionDetailSheet({super.key, required this.transaction});

  static void show(BuildContext context, Transaction transaction) {
    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (_) => TransactionDetailSheet(transaction: transaction),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final canVoid = ref.watch(canProvider(Perm.posVoid));
    final dateFormat = AppDateFormat.dateTimeShort;
    final isCash = PaymentMethods.isCash(transaction.paymentMethod);
    final isTransfer = PaymentMethods.isTransfer(transaction.paymentMethod);
    final subtotal = transaction.resolvedSubtotal;
    final taxAmount = transaction.resolvedTax;

    // Status colours
    final pillBg = isCash
        ? const Color(0xFFF0FDF4)
        : (isTransfer ? const Color(0xFFFAF5FF) : const Color(0xFFEFF6FF));
    final pillText = isCash
        ? const Color(0xFF166534)
        : (isTransfer ? const Color(0xFF6B21A8) : const Color(0xFF1E40AF));
    final dotColor = isCash
        ? const Color(0xFF4ADE80)
        : (isTransfer ? const Color(0xFFA855F7) : const Color(0xFF3B82F6));
    final statusLabel = PaymentMethods.toUiLabel(transaction.paymentMethod);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle bar
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.accentSurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      isCash
                          ? Icons.receipt_long_rounded
                          : (isTransfer
                                ? Icons.account_balance_rounded
                                : Icons.credit_card_rounded),
                      size: 20,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transaction.invoiceNumber,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111827),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dateFormat.format(transaction.createdAt.toLocal()),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Color(0xFF111827)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            Divider(
              height: 1,
              color: AppColors.borderLight.withValues(alpha: 0.5),
            ),

            // Content
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Payment method badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pillText,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Tax exempt badge (Phase 3)
                    if (transaction.isTaxExempt) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD6EBF4), // Light blue
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 14,
                              color: Color(0xFF1A7A8A), // Dark teal
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Bebas Pajak',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1A7A8A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (transaction.taxExemptReason != null &&
                          transaction.taxExemptReason!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Alasan: ${transaction.taxExemptReason}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF6B7280),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                    ],

                    const SizedBox(height: 24),

                    if (transaction.isVoided) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.cancel_outlined,
                                  size: 18,
                                  color: Color(0xFFB91C1C),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Transaksi dibatalkan',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFB91C1C),
                                  ),
                                ),
                              ],
                            ),
                            if (transaction.voidReason?.isNotEmpty == true)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Alasan: ${transaction.voidReason}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF7F1D1D),
                                  ),
                                ),
                              ),
                            if (transaction.voidedAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Waktu: ${AppDateFormat.dateShort.format(transaction.voidedAt!)} '
                                  '${AppDateFormat.timeHm.format(transaction.voidedAt!)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF7F1D1D),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],

                    // Items section
                    const Text(
                      'Detail Pesanan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.borderLight.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        children: [
                          // Column header
                          const Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  'Item',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 1,
                                child: Text(
                                  'Qty',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'Subtotal',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Divider(
                            height: 1,
                            color: AppColors.borderLight.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 8),

                          // Item rows
                          ...transaction.items.map(
                            (item) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.productName,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF111827),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '@ ${NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(item.productPrice)}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 1,
                                    child: Text(
                                      '${item.quantity}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF111827),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      NumberFormat.currency(
                                        locale: 'id',
                                        symbol: 'Rp ',
                                        decimalDigits: 0,
                                      ).format(item.subtotal),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF111827),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Summary section
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          _summaryRow('Subtotal', subtotal),

                          // Discount (Phase 3)
                          if (transaction.discountAmount > 0) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Diskon',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFFfbbf24), // Orange
                                  ),
                                ),
                                Text(
                                  '- ${NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(transaction.discountAmount)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFfbbf24),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          // Tax
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                taxAmount > 0
                                    ? 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)'
                                    : 'Pajak',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: taxAmount > 0
                                      ? const Color(0xFF4AACCF)
                                      : const Color(0xFF6B7280),
                                ),
                              ),
                              Text(
                                taxAmount > 0
                                    ? '+ ${NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(taxAmount)}'
                                    : 'Rp 0',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: taxAmount > 0
                                      ? const Color(0xFF4AACCF)
                                      : const Color(0xFF111827),
                                ),
                              ),
                            ],
                          ),

                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Divider(
                              height: 1,
                              color: AppColors.borderLight.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF111827),
                                ),
                              ),
                              Text(
                                NumberFormat.currency(
                                  locale: 'id',
                                  symbol: 'Rp ',
                                  decimalDigits: 0,
                                ).format(transaction.totalAmount),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF111827),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Bottom action: reprint (+ batalkan bila transaksi masih aktif)
            Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(
                    color: AppColors.borderLight.withValues(alpha: 0.5),
                  ),
                ),
              ),
              child: transaction.isVoided
                  ? const Text(
                      'Struk transaksi yang dibatalkan tidak dapat dicetak ulang.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final profile = ref
                                  .read(profileProvider)
                                  .asData
                                  ?.value;
                              final cashierDisplayName =
                                  profile?.fullName.isNotEmpty == true
                                  ? profile!.fullName
                                  : 'Kasir';
                              ReceiptService.showReceiptDialog(
                                context,
                                transaction,
                                statusLabel,
                                settings,
                                cashierName: cashierDisplayName,
                              );
                            },
                            icon: const Icon(Icons.print_outlined, size: 20),
                            label: const Text(
                              'Cetak Ulang Struk',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                        if (canVoid) ...[
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            onPressed: () => _confirmVoid(context, ref),
                            icon: const Icon(Icons.undo_rounded, size: 20),
                            label: const Text(
                              'Batalkan',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.error,
                              side: BorderSide(
                                color: AppColors.error.withValues(alpha: 0.5),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Minta alasan dan bukti PIN, lalu panggil RPC `void_transaction_v2`.
  ///
  /// RPC akan menandai transaksi `voided`, mencatat alasan + pelakunya, dan
  /// mengembalikan stok produk bila inventaris toko aktif. Karena semua
  /// ringkasan memfilter `status = completed`, transaksi yang dibatalkan
  /// langsung hilang dari dashboard, daftar transaksi, dan laporan.
  Future<void> _confirmVoid(BuildContext context, WidgetRef ref) async {
    final reason = await _askVoidReason(context);
    if (reason == null || !context.mounted) return;
    final pinVerified = await _askVoidPin(context);
    if (pinVerified != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      await ref
          .read(transactionServiceProvider)
          .voidTransaction(transaction.id, reason);

      ref.invalidate(todayStatsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(dailySalesProvider);
      ref.invalidate(filteredTransactionsProvider);
      ref.invalidate(reportDataProvider);

      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Transaksi ${transaction.invoiceNumber} dibatalkan'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(_voidErrorMessage(e)),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<bool?> _askVoidPin(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konfirmasi PIN'),
        content: VoidPinPrompt(
          onVerified: () => Navigator.pop(dialogContext, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
        ],
      ),
    );
  }

  String _voidErrorMessage(Object error) {
    switch (errorCode(error)) {
      case '0A000':
        return 'Perbarui aplikasi untuk membatalkan transaksi.';
      case '42501':
        return 'PIN salah atau kedaluwarsa, atau Anda tidak memiliki izin.';
      default:
        return userMessage(error);
    }
  }

  /// Dialog alasan pembatalan. Mengembalikan `null` bila pengguna menolak.
  Future<String?> _askVoidReason(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (_) =>
          _VoidReasonDialog(invoiceNumber: transaction.invoiceNumber),
    );
  }

  Widget _summaryRow(String label, int value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
        ),
        Text(
          NumberFormat.currency(
            locale: 'id',
            symbol: 'Rp ',
            decimalDigits: 0,
          ).format(value),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF111827),
          ),
        ),
      ],
    );
  }
}

class _VoidReasonDialog extends StatefulWidget {
  const _VoidReasonDialog({required this.invoiceNumber});

  final String invoiceNumber;

  @override
  State<_VoidReasonDialog> createState() => _VoidReasonDialogState();
}

class _VoidReasonDialogState extends State<_VoidReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _controller.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Batalkan transaksi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Transaksi ${widget.invoiceNumber} akan ditandai '
            'batal dan tidak dihitung di ringkasan maupun laporan. '
            'Stok yang terpakai dikembalikan bila inventaris aktif.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Alasan pembatalan (wajib diisi)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tidak'),
        ),
        TextButton(
          onPressed: canSubmit
              ? () => Navigator.pop(context, _controller.text.trim())
              : null,
          child: const Text(
            'Ya, batalkan',
            style: TextStyle(color: AppColors.error),
          ),
        ),
      ],
    );
  }
}
