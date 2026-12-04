import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/app_theme.dart';
import '../../config/app_constants.dart';
import '../../utils/app_error_message.dart';
import '../../utils/currency_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/saved_order_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/ticket_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../config/permissions.dart';
import '../../utils/adaptive_modal.dart';
import '../../utils/responsive.dart';
import 'widgets/cart_tablet_frame.dart';
import 'widgets/cart_price_summary.dart';
import 'widgets/cart_quick_cash_row.dart';
import 'widgets/cart_item_list.dart';
import 'widgets/cart_payment_method_tab.dart';
import 'widgets/cart_action_button.dart';
import 'widgets/cart_print_options_sheet.dart';
import 'widgets/cart_save_order_sheet.dart';
import 'widgets/cart_clear_confirm_dialog.dart';
import 'widgets/cart_colors.dart';
import '../../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../../features/cash_shift/providers/cash_register_status_provider.dart';
import 'widgets/open_cash_register_popup.dart';
import '../../utils/date_range.dart';
import '../../utils/idempotency.dart';
import '../../services/receipt_service.dart';
import '../../models/transaction.dart';
import '../../models/transaction_item.dart';
import '../../models/product.dart';
import '../../utils/date_format.dart';
import 'package:intl/intl.dart';
import 'cart_checkout_actions.dart';

export 'cart_checkout_actions.dart';

List<int> cartQuickCashSuggestions(int grandTotal) {
  if (grandTotal <= 0) return [10000, 20000, 50000, 100000];
  final suggestions = <int>{};

  // Exact amount
  suggestions.add(grandTotal);

  // Next round 10.000
  final next10k = ((grandTotal + 9999) ~/ 10000) * 10000;
  if (next10k > grandTotal) suggestions.add(next10k);

  // Next round 50.000
  final next50k = ((grandTotal + 49999) ~/ 50000) * 50000;
  if (next50k > grandTotal) suggestions.add(next50k);

  // Next round 100.000
  final next100k = ((grandTotal + 99999) ~/ 100000) * 100000;
  if (next100k > grandTotal) suggestions.add(next100k);

  // Ensure common bill notes for small totals
  if (grandTotal < 50000) suggestions.add(50000);
  if (grandTotal < 100000) suggestions.add(100000);

  final list = suggestions.toList()..sort();
  return list.take(4).toList();
}

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _isProcessing = false;

  /// Kunci idempotensi checkout: dibentuk sekali per percobaan pembayaran dan
  /// dipakai ulang saat retry agar transaksi/stok tidak terduplikasi.
  String? _checkoutIdempotencyKey;
  String? _checkoutInvoiceNumber;
  String _selectedPaymentMethod = PaymentMethods.tunaiLabel;
  int _receivedAmount = 0;
  final _amountController = TextEditingController();

  // Diskon & pembebasan pajak tinggal di ticketDiscountProvider, supaya panel
  // tiket tablet dan layar ini menampilkan angka yang sama.
  final _discountController = TextEditingController();
  final _taxExemptReasonController = TextEditingController();

  int get _discountAmount => ref.read(ticketDiscountProvider).amount;
  bool get _isTaxExempt => ref.read(ticketDiscountProvider).isTaxExempt;
  String get _taxExemptReason =>
      ref.read(ticketDiscountProvider).taxExemptReason;

  final _currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void dispose() {
    _amountController.dispose();
    _discountController.dispose();
    _taxExemptReasonController.dispose();
    super.dispose();
  }

  void _updateAmount(int amount) {
    setState(() {
      _receivedAmount = amount;
      _amountController.text = _currencyFormatter.format(amount);
    });
  }

  /// Diskon dan bebas pajak hanya milik pemegang `pos.discount`. Saat izin
  /// hilang (refresh izin, ganti cabang, atau akses gagal dimuat), nilai tiket
  /// dikembalikan netral sebelum checkout supaya server tidak menolak.
  void _resetDiscountIfForbidden(bool canDiscount) {
    if (canDiscount) return;
    final discount = ref.read(ticketDiscountProvider);
    final hasValue =
        discount.amount != 0 ||
        discount.isTaxExempt ||
        discount.taxExemptReason.isNotEmpty ||
        _discountController.text.isNotEmpty ||
        _taxExemptReasonController.text.isNotEmpty;
    if (!hasValue) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(ticketDiscountProvider.notifier).reset();
      _discountController.clear();
      _taxExemptReasonController.clear();
    });
  }

  Future<void> _confirmClearCart() async {
    final confirm = await showAdaptiveSheet<bool>(
      context: context,
      isScrollControlled: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CartClearConfirmDialog(
        onCancel: () => Navigator.pop(ctx, false),
        onConfirm: () => Navigator.pop(ctx, true),
      ),
    );

    if (confirm != true || !mounted) return;

    ref.read(cartProvider.notifier).clear();
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Keranjang berhasil dikosongkan'),
        backgroundColor: CartColors.navyPrimary,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _handleRemoveItem(Product product) {
    ref.read(cartProvider.notifier).removeItem(product);
    if (ref.read(cartProvider).isEmpty && mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Semua produk telah dihapus dari keranjang'),
          backgroundColor: CartColors.navyPrimary,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final blockedProducts = ref.watch(blockedCartProductIdsProvider);
    final cartTotal = ref.watch(cartTotalProvider);
    final settings = ref.watch(settingsProvider);
    final totals = ref.watch(ticketTotalsProvider);
    final canDiscount = canWidget(ref, Perm.posDiscount);
    _resetDiscountIfForbidden(canDiscount);

    // Satu sumber hitungan dengan panel tiket tablet.
    final grandTotal = totals.total;
    final itemCount = cart.fold<int>(0, (sum, i) => sum + i.quantity);

    void selectPaymentMethod(String label) {
      setState(() => _selectedPaymentMethod = label);
    }

    final screen = Scaffold(
      backgroundColor: CartColors.bg,
      appBar: AppBar(
        backgroundColor: CartColors.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: CartColors.textPrimary,
          ),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Kembali',
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Pembayaran',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: CartColors.textPrimary,
              ),
            ),
            if (cart.isNotEmpty)
              Text(
                '$itemCount produk di keranjang',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ).tnum,
              ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(color: CartColors.border, height: 1),
        ),
        actions: [
          if (cart.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: _confirmClearCart,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: CartColors.redDanger,
                ),
                label: const Text(
                  'Hapus',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: CartColors.redDanger,
                  ),
                ),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  backgroundColor: AppColors.errorSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    side: BorderSide(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ─── SCROLLABLE ITEM LIST ───
            Expanded(
              child: cart.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Icon(
                              Icons.remove_shopping_cart_outlined,
                              size: 44,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Keranjang Masih Kosong',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: CartColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              'Pilih produk di layar kasir untuk mulai menambahkan item ke keranjang.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: AppColors.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              size: 18,
                            ),
                            label: const Text('Kembali ke Kasir'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 12,
                              ),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusMd,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : CartItemList(
                      cart: cart,
                      blockedProducts: blockedProducts,
                      onAdd: (product) => ref
                          .read(cartProvider.notifier)
                          .addItem(
                            product,
                            checkStock:
                                settings.inventoryEnabled && product.trackStock,
                            availableStock: product.currentStock,
                          ),
                      onRemove: _handleRemoveItem,
                    ),
            ),

            // ─── BOTTOM FIXED PAYMENT PANEL ───
            if (cart.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppTheme.radius2xl),
                  ),
                  border: const Border(
                    top: BorderSide(color: AppColors.border, width: 1),
                  ),
                  boxShadow: AppTheme.shadowMd,
                ),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. PAYMENT METHOD SELECTOR (Segmented Pills)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusLg,
                          ),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            CartPaymentMethodTab(
                              label: PaymentMethods.tunaiLabel,
                              icon: Icons.payments_rounded,
                              isSelected:
                                  _selectedPaymentMethod ==
                                  PaymentMethods.tunaiLabel,
                              onSelected: selectPaymentMethod,
                            ),
                            const SizedBox(width: 4),
                            CartPaymentMethodTab(
                              label: PaymentMethods.edcLabel,
                              icon: Icons.credit_card_rounded,
                              isSelected:
                                  _selectedPaymentMethod ==
                                  PaymentMethods.edcLabel,
                              onSelected: selectPaymentMethod,
                            ),
                            const SizedBox(width: 4),
                            CartPaymentMethodTab(
                              label: PaymentMethods.transferLabel,
                              icon: Icons.account_balance_rounded,
                              isSelected:
                                  _selectedPaymentMethod ==
                                  PaymentMethods.transferLabel,
                              onSelected: selectPaymentMethod,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. CASH INPUT & QUICK CHIPS (Only if Tunai)
                      if (_selectedPaymentMethod ==
                          PaymentMethods.tunaiLabel) ...[
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: TextField(
                                  controller: _amountController,
                                  keyboardType: TextInputType.number,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      )
                                      .tnum,
                                  decoration: InputDecoration(
                                    hintText: 'Uang diterima',
                                    hintStyle: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textSecondary,
                                    ),
                                    prefixIcon: const Padding(
                                      padding: EdgeInsets.only(
                                        left: 12,
                                        right: 8,
                                      ),
                                      child: Text(
                                        'Rp',
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 0,
                                      minHeight: 0,
                                    ),
                                    filled: true,
                                    fillColor: AppColors.bg,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppTheme.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppTheme.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppTheme.radiusMd,
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.primary,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                  onChanged: (val) {
                                    final rawString = val.replaceAll(
                                      RegExp(r'[^0-9]'),
                                      '',
                                    );
                                    final rawInt = int.tryParse(rawString) ?? 0;
                                    setState(() => _receivedAmount = rawInt);
                                    final formatted = _currencyFormatter.format(
                                      rawInt,
                                    );
                                    _amountController.value = TextEditingValue(
                                      text: formatted,
                                      selection: TextSelection.collapsed(
                                        offset: formatted.length,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 48,
                              child: OutlinedButton(
                                onPressed: () => _updateAmount(grandTotal),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  backgroundColor: AppColors.bg,
                                  foregroundColor: AppColors.primary,
                                  side: const BorderSide(
                                    color: AppColors.border,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppTheme.radiusMd,
                                    ),
                                  ),
                                ),
                                child: const Text('Pas'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Quick Cash Suggestions Row
                        CartQuickCashRow(
                          suggestions: cartQuickCashSuggestions(grandTotal),
                          grandTotal: grandTotal,
                          receivedAmount: _receivedAmount,
                          onAmountSelected: _updateAmount,
                        ),
                        const SizedBox(height: 10),
                      ],

                      // 3. DISCOUNT FIELD (Clean Row)
                      if (canDiscount) ...[
                        SizedBox(
                          height: 44,
                          child: TextField(
                            controller: _discountController,
                            keyboardType: TextInputType.number,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                )
                                .tnum,
                            decoration: InputDecoration(
                              hintText: 'Diskon nominal (opsional)',
                              hintStyle: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                              prefixIcon: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Icon(
                                  Icons.discount_outlined,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 0,
                                minHeight: 0,
                              ),
                              suffixIcon: _discountAmount > 0
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: AppColors.textSecondary,
                                      ),
                                      onPressed: () {
                                        ref
                                            .read(
                                              ticketDiscountProvider.notifier,
                                            )
                                            .setAmount(0);
                                        _discountController.clear();
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: AppColors.bg,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusMd,
                                ),
                                borderSide: const BorderSide(
                                  color: AppColors.border,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusMd,
                                ),
                                borderSide: const BorderSide(
                                  color: AppColors.border,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusMd,
                                ),
                                borderSide: const BorderSide(
                                  color: AppColors.primary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            onChanged: (val) {
                              final rawString = val.replaceAll(
                                RegExp(r'[^0-9]'),
                                '',
                              );
                              final rawInt = int.tryParse(rawString) ?? 0;
                              ref
                                  .read(ticketDiscountProvider.notifier)
                                  .setAmount(rawInt);
                              final formatted = _currencyFormatter.format(
                                rawInt,
                              );
                              _discountController.value = TextEditingValue(
                                text: formatted,
                                selection: TextSelection.collapsed(
                                  offset: formatted.length,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // 4. TAX EXEMPT SWITCH & REASON (if tax enabled)
                      if (canDiscount && settings.taxEnabled) ...[
                        Container(
                          decoration: BoxDecoration(
                            color: _isTaxExempt
                                ? AppColors.successSurface
                                : AppColors.bg,
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusMd,
                            ),
                            border: Border.all(
                              color: _isTaxExempt
                                  ? AppColors.success.withValues(alpha: 0.45)
                                  : AppColors.border,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SwitchListTile(
                                value: _isTaxExempt,
                                onChanged: (val) {
                                  ref
                                      .read(ticketDiscountProvider.notifier)
                                      .setTaxExempt(isExempt: val);
                                  if (!val) {
                                    _taxExemptReasonController.clear();
                                  }
                                },
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 0,
                                ),
                                title: Text(
                                  'Bebas Pajak (Tax Exempt)',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: _isTaxExempt
                                        ? AppColors.onSuccessSurface
                                        : AppColors.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  _isTaxExempt
                                      ? 'Pajak (${settings.taxRate.toStringAsFixed(0)}%) dinonaktifkan untuk transaksi ini'
                                      : 'Pajak (${settings.taxRate.toStringAsFixed(0)}%) dihitung otomatis',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    color: _isTaxExempt
                                        ? AppColors.onSuccessSurface
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                activeThumbColor: AppColors.success,
                              ),
                              if (_isTaxExempt)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    0,
                                    12,
                                    10,
                                  ),
                                  child: SizedBox(
                                    height: 40,
                                    child: TextField(
                                      controller: _taxExemptReasonController,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                      decoration: InputDecoration(
                                        hintText:
                                            'Alasan bebas pajak (wajib diisi)...',
                                        hintStyle: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                        filled: true,
                                        fillColor: AppColors.surface,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            AppTheme.radiusSm,
                                          ),
                                          borderSide: BorderSide(
                                            color: AppColors.success.withValues(
                                              alpha: 0.45,
                                            ),
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            AppTheme.radiusSm,
                                          ),
                                          borderSide: const BorderSide(
                                            color: AppColors.success,
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                      onChanged: (val) {
                                        ref
                                            .read(
                                              ticketDiscountProvider.notifier,
                                            )
                                            .setTaxExempt(
                                              isExempt: _isTaxExempt,
                                              reason: val.trim(),
                                            );
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // 5. BILL SUMMARY BREAKDOWN (100% WCAG AA contrast fix!)
                      CartPriceSummary(
                        totals: totals,
                        cartTotal: cartTotal,
                        discountAmount: _discountAmount,
                        isTaxExempt: _isTaxExempt,
                        settings: settings,
                        paymentMethod: _selectedPaymentMethod,
                        receivedAmount: _receivedAmount,
                      ),
                      const SizedBox(height: 14),

                      // 6. ACTION BAR (Print Bill, Save Order, Pay Button)
                      if (blockedProducts.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Keluarkan produk nonaktif sebelum membayar.',
                          ),
                        ),
                      Row(
                        children: [
                          CartActionButton(
                            isProcessing: _isProcessing,
                            icon: Icons.print_outlined,
                            tooltip: 'Cetak Tagihan / Tiket Dapur',
                            onPressed: () => _showPrintOptions(settings),
                          ),
                          const SizedBox(width: 8),
                          CartActionButton(
                            isProcessing: _isProcessing,
                            icon: Icons.bookmark_border_rounded,
                            tooltip: 'Simpan Pesanan (Hold)',
                            onPressed: () => _saveCurrentOrder(),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed:
                                  _isProcessing || blockedProducts.isNotEmpty
                                  ? null
                                  : () => _handlePaymentSubmit(settings),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                backgroundColor: AppColors.primary,
                                foregroundColor: AppColors.onPrimary,
                                disabledBackgroundColor:
                                    AppColors.textSecondary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusMd,
                                  ),
                                ),
                              ),
                              child: _isProcessing
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.onPrimary,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 18,
                                          color: AppColors.onPrimary,
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'Bayar ${formatCurrency(grandTotal)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.2,
                                            ).tnum,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    // Kasir tablet memakai panel tiket, tapi /cart tetap bisa dibuka langsung
    // (deep link, pesanan tersimpan). Di layar lebar isinya tidak dibiarkan
    // melar penuh, cukup kolom selebar 480dp di tengah.
    if (!context.isTablet) return screen;
    return CartTabletFrame(child: screen);
  }

  Future<void> _saveCurrentOrder() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    final activeId = ref.read(activeSavedOrderIdProvider);
    if (activeId != null) {
      try {
        await persistSavedOrderBeforeClearingCart(
          persist: () async {
            await ref
                .read(savedOrdersProvider.notifier)
                .updateOrder(activeId, cart);
          },
          clearCart: () => ref.read(cartProvider.notifier).clear(),
        );
        if (!mounted) return;
        ref.read(activeSavedOrderIdProvider.notifier).set(null);
        ref.read(activeSavedOrderNameProvider.notifier).set(null);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pesanan diperbarui di perangkat'),
            backgroundColor: AppColors.success,
          ),
        );
      } on SavedOrderPersistenceException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage(error)),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    final tableController = TextEditingController();
    final tableName = await showAdaptiveSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) => CartSaveOrderSheet(
            tableController: tableController,
            viewInsetsBottom: MediaQuery.of(ctx).viewInsets.bottom,
            onPreset: (preset) {
              setModalState(() {
                tableController.text = preset;
                tableController.selection = TextSelection.fromPosition(
                  TextPosition(offset: preset.length),
                );
              });
            },
            onChanged: (_) => setModalState(() {}),
            onClear: () {
              setModalState(() {
                tableController.clear();
              });
            },
            onCancel: () => Navigator.pop(ctx),
            onSave: () {
              final name = tableController.text.trim();
              if (name.isEmpty) {
                Navigator.pop(
                  ctx,
                  'Pesanan ${AppDateFormat.timeHm.format(DateTime.now())}',
                );
              } else {
                Navigator.pop(ctx, name);
              }
            },
          ),
        );
      },
    );

    tableController.dispose();

    if (tableName != null && mounted) {
      try {
        await persistSavedOrderBeforeClearingCart(
          persist: () async {
            await ref
                .read(savedOrdersProvider.notifier)
                .saveOrder(tableName, cart);
          },
          clearCart: () => ref.read(cartProvider.notifier).clear(),
        );
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pesanan "$tableName" tersimpan di perangkat'),
            backgroundColor: AppColors.success,
          ),
        );
      } on SavedOrderPersistenceException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage(error)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _showPrintOptions(SettingsState settings) async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Keranjang masih kosong')));
      return;
    }

    showAdaptiveSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => CartPrintOptionsSheet(
        onPrintBill: (receiptType) {
          Navigator.pop(sheetContext);
          _printBill(settings, receiptType: receiptType);
        },
      ),
    );
  }

  Future<void> _printBill(
    SettingsState settings, {
    String receiptType = 'Tagihan',
  }) async {
    final cart = ref.read(cartProvider);
    final totals = ref.read(ticketTotalsProvider);
    final activeOrderName = ref.read(activeSavedOrderNameProvider);
    final profile = ref.read(profileProvider).asData?.value;
    final cashierName = profile?.fullName.isNotEmpty == true
        ? profile!.fullName
        : 'Kasir';

    final dummyTransaction = Transaction(
      id: receiptType == 'Dapur' ? 'kitchen_order' : 'bill',
      invoiceNumber: receiptType == 'Dapur'
          ? (activeOrderName != null
                ? 'DAPUR: $activeOrderName'
                : 'PESANAN DAPUR')
          : (activeOrderName != null ? 'TAGIHAN: $activeOrderName' : '-'),
      totalAmount: totals.total,
      paymentMethod: receiptType == 'Dapur' ? 'Pesanan Dapur' : 'Belum Lunas',
      cashierId: cashierName,
      createdAt: DateRange.nowJakarta(),
      subtotalAmount: totals.subtotal,
      discountAmount: totals.discount,
      taxAmount: totals.tax,
      items: cart
          .map(
            (c) => TransactionItem(
              id: 'bill_item',
              transactionId: 'bill',
              productId: c.product.id,
              productName: c.product.name,
              productPrice: c.product.price,
              quantity: c.quantity,
              subtotal: c.subtotal,
            ),
          )
          .toList(),
    );

    ReceiptService.showReceiptDialog(
      context,
      dummyTransaction,
      receiptType == 'Dapur' ? 'Pesanan Dapur' : 'Belum Lunas',
      settings,
      isBill: receiptType == 'Tagihan',
      receiptType: receiptType,
      cashierName: cashierName,
      orderName: activeOrderName,
    );
  }

  Future<void> _processPayment(
    String method,
    SettingsState settings, {
    int? receivedAmount,
  }) async {
    if (_isProcessing) return;

    final userId = ref.read(currentUserProvider)?.id;
    if (ref.read(blockedCartProductIdsProvider).isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Keluarkan produk nonaktif sebelum membayar.'),
        ),
      );
      return;
    }
    final cashRegister = ref.read(cashRegisterStatusProvider);
    final register = cashRegister.register;
    final blockReason = checkoutRegisterShiftBlockReason(
      register: register,
      shift: cashRegister.shift,
      userId: userId,
      canSelectRegister: ref.read(canProvider(Perm.shiftManage)),
    );
    if (blockReason != null || cashRegister.mode != CashRegisterMode.open) {
      if (mounted) {
        if (userId == null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(blockReason!)));
        } else {
          _showCashRegisterPaymentNotice();
        }
      }
      return;
    }
    final cashierId = userId!;

    setState(() => _isProcessing = true);

    try {
      final cart = ref.read(cartProvider);

      final nowJakarta = DateRange.nowJakarta();
      final datePart = AppDateFormat.compactDateTimestamp.format(nowJakarta);
      final randomSuffix = (Random().nextInt(9000) + 1000).toString();
      final invoiceNumber = _checkoutInvoiceNumber ??=
          'INV-$datePart-$randomSuffix';

      final items = cart
          .map(
            (cartItem) => {
              'product_id': cartItem.product.id,
              'product_name': cartItem.product.name,
              'product_price': cartItem.product.price,
              'quantity': cartItem.quantity,
              'subtotal': cartItem.subtotal,
              'discount_amount': 0,
            },
          )
          .toList();

      // Map UI payment method names to database-accepted values
      final backendMethod = PaymentMethods.toDbValue(method);

      final totalForServer = ref.read(ticketTotalsProvider).total;

      final transactionService = ref.read(transactionServiceProvider);
      final checkoutKey = _checkoutIdempotencyKey ??= Idempotency.newKey(
        'sale',
      );
      final activeId = ref.read(activeSavedOrderIdProvider);
      final activeServerId = activeId == null
          ? null
          : ref.read(savedOrdersProvider.notifier).serverIdFor(activeId);
      final isServerSavedOrder = activeServerId != null;
      final transaction = isServerSavedOrder
          ? await transactionService.checkoutSavedOrder(
              registerId: register!.id,
              orderId: activeServerId,
              invoiceNumber: invoiceNumber,
              totalAmount: totalForServer,
              paymentMethod: backendMethod,
              cashierId: cashierId,
              items: items,
              discountAmount: _discountAmount,
              isTaxExempt: _isTaxExempt,
              taxExemptReason: _isTaxExempt ? _taxExemptReason : null,
              idempotencyKey: checkoutKey,
            )
          : await transactionService.createTransaction(
              registerId: register!.id,
              invoiceNumber: invoiceNumber,
              totalAmount: totalForServer,
              paymentMethod: backendMethod,
              cashierId: cashierId,
              items: items,
              discountAmount: _discountAmount,
              isTaxExempt: _isTaxExempt,
              taxExemptReason: _isTaxExempt ? _taxExemptReason : null,
              idempotencyKey: checkoutKey,
            );

      final activeOrderName = ref.read(activeSavedOrderNameProvider);
      final profile = ref.read(profileProvider).asData?.value;
      final cashierDisplayName = profile?.fullName.isNotEmpty == true
          ? profile!.fullName
          : 'Kasir';

      if (activeId != null) {
        await ref
            .read(savedOrdersProvider.notifier)
            .convertToSale(
              activeId,
              transaction.id,
              serverAlreadyConverted: isServerSavedOrder,
            );
        ref.read(activeSavedOrderIdProvider.notifier).set(null);
        ref.read(activeSavedOrderNameProvider.notifier).set(null);
      }

      // Hapus key dan keranjang hanya setelah cleanup saved order selesai.
      // Jika cleanup lokal gagal, retry tetap memakai key sale yang sama.
      _checkoutIdempotencyKey = null;
      _checkoutInvoiceNumber = null;
      ref.read(cartProvider.notifier).clear();

      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(dailySalesProvider);
      ref.invalidate(todayStatsProvider);
      ref.invalidate(reportDataProvider);
      ref.invalidate(
        dailySummaryProvider(DateRange.startOfDay(DateRange.nowJakarta())),
      );
      ref.invalidate(recentSummariesProvider(30));

      // Stok produk dipotong di server oleh RPC: refresh cache produk agar
      // badge sisa stok di POS & daftar produk langsung ikut berubah.
      ref.invalidate(productsProvider);
      ref.invalidate(productCountProvider);

      if (mounted) {
        Navigator.pop(context);
        presentCanonicalCheckoutReceipt(
          context: context,
          serverTransaction: transaction,
          method: method,
          settings: settings,
          receivedAmount: receivedAmount,
          changeAmount: receivedAmount == null
              ? null
              : receivedAmount - transaction.totalAmount,
          cashierName: cashierDisplayName,
          orderName: activeOrderName,
        );
      }
    } catch (e) {
      if (mounted) {
        ref.read(cartProvider.notifier).markCheckoutRejection(e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage(e)),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  void _showCashRegisterPaymentNotice() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Consumer(
        builder: (context, ref, _) {
          final status = ref.watch(cashRegisterStatusProvider);
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusXl),
            ),
            scrollable: true,
            title: const Text('Pembayaran'),
            content: status.mode == CashRegisterMode.open
                ? const Text('Kasir sudah terbuka. Coba bayar lagi.')
                : CashRegisterNotice(status: status),
            actions: [
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Kembali'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _handlePaymentSubmit(SettingsState settings) {
    if (ref.read(cashRegisterStatusProvider).mode != CashRegisterMode.open) {
      _showCashRegisterPaymentNotice();
      return;
    }
    // Validate discount amount
    if (_discountAmount < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nominal diskon tidak boleh negatif'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final totals = ref.read(ticketTotalsProvider);
    if (_discountAmount > totals.subtotal) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nominal diskon tidak boleh lebih besar dari subtotal'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    // Validate tax exempt reason
    if (_isTaxExempt && _taxExemptReason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alasan bebas pajak wajib diisi'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_selectedPaymentMethod == PaymentMethods.tunaiLabel) {
      final total = totals.total;
      if (_receivedAmount < total) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nominal uang diterima kurang dari total tagihan'),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
      _processPayment(
        PaymentMethods.tunaiLabel,
        settings,
        receivedAmount: _receivedAmount,
      );
    } else {
      final isEdc = _selectedPaymentMethod == PaymentMethods.edcLabel;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusXl),
          ),
          title: const Text(
            'Konfirmasi Pembayaran',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          content: Text(
            isEdc
                ? 'Apakah pelanggan sudah berhasil melakukan pembayaran via Mesin EDC?'
                : 'Apakah pelanggan sudah berhasil melakukan transfer bank?',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: AppColors.textSecondary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _processPayment(_selectedPaymentMethod, settings);
              },
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
              child: const Text('Ya, Sudah'),
            ),
          ],
        ),
      );
    }
  }
}
