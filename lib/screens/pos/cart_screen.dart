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
import 'widgets/cart_item_tile.dart';
import '../../providers/saved_order_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/ticket_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../config/permissions.dart';
import '../../utils/adaptive_modal.dart';
import '../../utils/responsive.dart';
import '../../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../../features/cash_shift/models/cash_shift.dart';
import '../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../models/register.dart';
import '../../providers/register_provider.dart';
import '../../utils/date_range.dart';
import '../../utils/idempotency.dart';
import '../../services/receipt_service.dart';
import '../../models/transaction.dart';
import '../../models/transaction_item.dart';
import '../../models/product.dart';
import '../../utils/date_format.dart';
import 'package:intl/intl.dart';

Future<void> persistSavedOrderBeforeClearingCart({
  required Future<void> Function() persist,
  required void Function() clearCart,
}) async {
  await persist();
  clearCart();
}

String? checkoutRegisterShiftBlockReason({
  required Register? register,
  required CashShift? shift,
  required String? userId,
}) {
  if (userId == null) {
    return 'Sesi login telah berakhir. Silakan login ulang.';
  }
  if (register == null) {
    return 'Pilih register di menu Shift Kasir sebelum menerima pembayaran.';
  }
  if (!register.isActive) return 'Register yang dipilih sudah tidak aktif.';
  if (shift == null || !shift.isOpen) {
    return 'Buka shift pada register yang dipilih sebelum menerima pembayaran.';
  }
  if (shift.registerId != register.id) {
    return 'Shift aktif tidak sesuai dengan register yang dipilih.';
  }
  if (shift.openedBy != userId) {
    return 'Shift register ini dibuka oleh kasir lain.';
  }
  return null;
}

Future<bool> runCheckoutWhenAuthorized({
  required String? blockReason,
  required Future<void> Function() checkout,
}) async {
  if (blockReason != null) return false;
  await checkout();
  return true;
}

typedef CheckoutReceiptPresenter =
    void Function(
      BuildContext context,
      Transaction transaction,
      String method,
      SettingsState settings, {
      int? receivedAmount,
      int? changeAmount,
      bool isBill,
      String receiptType,
      bool isPreviewOnly,
      String? cashierName,
      String? orderName,
    });

void presentCanonicalCheckoutReceipt({
  required BuildContext context,
  required Transaction serverTransaction,
  required String method,
  required SettingsState settings,
  int? receivedAmount,
  int? changeAmount,
  String? cashierName,
  String? orderName,
  CheckoutReceiptPresenter? presenter,
}) {
  final showReceipt = presenter ?? ReceiptService.showReceiptDialog;
  showReceipt(
    context,
    serverTransaction,
    method,
    settings,
    receivedAmount: receivedAmount,
    changeAmount: changeAmount,
    isBill: false,
    receiptType: 'Pembayaran',
    isPreviewOnly: false,
    cashierName: cashierName,
    orderName: orderName,
  );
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

  // Design Tokens (Slate Navy palette matching POS and Dashboard)
  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _surface = Colors.white;
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textPrimary = Color(0xFF0F172A);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _navyPrimary = Color(0xFF0F172A);
  static const Color _greenSuccess = Color(0xFF16A34A);
  static const Color _redDanger = Color(0xFFDC2626);
  static const Color _amberWarning = Color(0xFFD97706);
  static const Color _skyTax = Color(0xFF0284C7);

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

  List<int> _getQuickCashSuggestions(int grandTotal) {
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

  Future<void> _confirmClearCart() async {
    final confirm = await showAdaptiveSheet<bool>(
      context: context,
      isScrollControlled: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: const BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Icon(
                Icons.delete_sweep_outlined,
                color: _redDanger,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Kosongkan Keranjang?',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Semua produk yang ada di keranjang akan dihapus dan Anda akan kembali ke layar kasir.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                color: Color(0xFF475569),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Batal',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _redDanger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Kosongkan',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirm != true || !mounted) return;

    ref.read(cartProvider.notifier).clear();
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Keranjang berhasil dikosongkan'),
        backgroundColor: _navyPrimary,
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
          backgroundColor: _navyPrimary,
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
    final taxAmount = totals.tax;
    final grandTotal = totals.total;
    final itemCount = cart.fold<int>(0, (sum, i) => sum + i.quantity);

    final screen = Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: _textPrimary,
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
                color: _textPrimary,
              ),
            ),
            if (cart.isNotEmpty)
              Text(
                '$itemCount produk di keranjang',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: _textSecondary,
                ),
              ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(color: _border, height: 1),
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
                  color: _redDanger,
                ),
                label: const Text(
                  'Hapus',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _redDanger,
                  ),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  backgroundColor: const Color(0xFFFEF2F2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: const BorderSide(color: Color(0xFFFECACA)),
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
                              color: const Color(0xFFF1F5F9),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: const Icon(
                              Icons.remove_shopping_cart_outlined,
                              size: 44,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Keranjang Masih Kosong',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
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
                                color: Color(0xFF475569),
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
                            label: const Text(
                              'Kembali ke Kasir',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _navyPrimary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 12,
                              ),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      itemCount: cart.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = cart[index];
                        return CartItemTile(
                          item: item,
                          isInactive: blockedProducts.contains(item.product.id),
                          onAdd: blockedProducts.contains(item.product.id)
                              ? null
                              : () => ref
                                    .read(cartProvider.notifier)
                                    .addItem(
                                      item.product,
                                      checkStock:
                                          settings.inventoryEnabled &&
                                          item.product.trackStock,
                                      availableStock: item.product.currentStock,
                                    ),
                          onRemove: () => _handleRemoveItem(item.product),
                        );
                      },
                    ),
            ),

            // ─── BOTTOM FIXED PAYMENT PANEL ───
            if (cart.isNotEmpty)
              Container(
                decoration: const BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border(top: BorderSide(color: _border, width: 1.5)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x0C0F172A),
                      blurRadius: 20,
                      offset: Offset(0, -6),
                    ),
                  ],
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
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: [
                            _buildPaymentMethodTab(
                              label: PaymentMethods.tunaiLabel,
                              icon: Icons.payments_rounded,
                            ),
                            const SizedBox(width: 4),
                            _buildPaymentMethodTab(
                              label: PaymentMethods.edcLabel,
                              icon: Icons.credit_card_rounded,
                            ),
                            const SizedBox(width: 4),
                            _buildPaymentMethodTab(
                              label: PaymentMethods.transferLabel,
                              icon: Icons.account_balance_rounded,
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
                                height: 42,
                                child: TextField(
                                  controller: _amountController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _textPrimary,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Uang diterima',
                                    hintStyle: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: _textSecondary,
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
                                          color: _textSecondary,
                                        ),
                                      ),
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 0,
                                      minHeight: 0,
                                    ),
                                    filled: true,
                                    fillColor: const Color(0xFFF8FAFC),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: _border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: _border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: _navyPrimary,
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
                              height: 42,
                              child: OutlinedButton(
                                onPressed: () => _updateAmount(grandTotal),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFF8FAFC),
                                  foregroundColor: _navyPrimary,
                                  side: const BorderSide(color: _border),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: const Text(
                                  'Pas',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Quick Cash Suggestions Row
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _getQuickCashSuggestions(grandTotal).map((
                            amount,
                          ) {
                            final isPas = amount == grandTotal;
                            final isSelected = _receivedAmount == amount;
                            final label = isPas
                                ? 'Pas (${formatCurrency(amount)})'
                                : formatCurrency(amount);

                            return InkWell(
                              onTap: () => _updateAmount(amount),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? _navyPrimary
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected ? _navyPrimary : _border,
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white
                                        : _navyPrimary,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // 3. DISCOUNT FIELD (Clean Row)
                      if (canDiscount) ...[
                        SizedBox(
                          height: 40,
                          child: TextField(
                            controller: _discountController,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Diskon nominal (opsional)',
                              hintStyle: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12.5,
                                color: _textSecondary,
                              ),
                              prefixIcon: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Icon(
                                  Icons.discount_outlined,
                                  size: 18,
                                  color: _textSecondary,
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
                                        color: _textSecondary,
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
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: _border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: _border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: _navyPrimary,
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
                                ? const Color(0xFFF0FDF4)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _isTaxExempt
                                  ? const Color(0xFF86EFAC)
                                  : _border,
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
                                        ? const Color(0xFF15803D)
                                        : _textPrimary,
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
                                        ? const Color(0xFF16A34A)
                                        : _textSecondary,
                                  ),
                                ),
                                activeThumbColor: _greenSuccess,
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
                                    height: 38,
                                    child: TextField(
                                      controller: _taxExemptReasonController,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: _textPrimary,
                                      ),
                                      decoration: InputDecoration(
                                        hintText:
                                            'Alasan bebas pajak (wajib diisi)...',
                                        hintStyle: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 12,
                                          color: Color(0xFF94A3B8),
                                        ),
                                        filled: true,
                                        fillColor: Colors.white,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFF86EFAC),
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          borderSide: const BorderSide(
                                            color: _greenSuccess,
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
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                        ),
                        child: Column(
                          children: [
                            // Subtotal
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Subtotal',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: _textSecondary,
                                  ),
                                ),
                                Text(
                                  formatCurrency(cartTotal),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _textPrimary,
                                  ),
                                ),
                              ],
                            ),

                            // Discount (if any)
                            if (_discountAmount > 0) ...[
                              const SizedBox(height: 5),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Diskon',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: _amberWarning,
                                    ),
                                  ),
                                  Text(
                                    '- ${formatCurrency(_discountAmount)}',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _amberWarning,
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            // Tax (if enabled)
                            if (settings.taxEnabled) ...[
                              const SizedBox(height: 5),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _isTaxExempt
                                        ? 'Pajak (Bebas Pajak)'
                                        : 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: _isTaxExempt
                                          ? _greenSuccess
                                          : _skyTax,
                                    ),
                                  ),
                                  Text(
                                    _isTaxExempt
                                        ? 'Rp 0'
                                        : '+ ${formatCurrency(taxAmount)}',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _isTaxExempt
                                          ? _greenSuccess
                                          : _skyTax,
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Divider(color: _border, height: 1),
                            ),

                            // Grand Total Row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                const Text(
                                  'Total Tagihan',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _textPrimary,
                                  ),
                                ),
                                Text(
                                  formatCurrency(grandTotal),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: _textPrimary,
                                  ),
                                ),
                              ],
                            ),

                            // Kembalian (if cash and received amount entered)
                            if (_selectedPaymentMethod ==
                                    PaymentMethods.tunaiLabel &&
                                _receivedAmount > 0) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _receivedAmount >= grandTotal
                                      ? const Color(0xFFF0FDF4)
                                      : const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _receivedAmount >= grandTotal
                                        ? const Color(0xFFBBF7D0)
                                        : const Color(0xFFFECACA),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _receivedAmount >= grandTotal
                                          ? 'Kembalian'
                                          : 'Uang Kurang',
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: _receivedAmount >= grandTotal
                                            ? _greenSuccess
                                            : _redDanger,
                                      ),
                                    ),
                                    Text(
                                      _receivedAmount >= grandTotal
                                          ? formatCurrency(
                                              _receivedAmount - grandTotal,
                                            )
                                          : formatCurrency(
                                              grandTotal - _receivedAmount,
                                            ),
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: _receivedAmount >= grandTotal
                                            ? _greenSuccess
                                            : _redDanger,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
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
                          _actionBtn(
                            icon: Icons.print_outlined,
                            tooltip: 'Cetak Tagihan / Tiket Dapur',
                            onTap: () => _showPrintOptions(settings),
                          ),
                          const SizedBox(width: 8),
                          _actionBtn(
                            icon: Icons.bookmark_border_rounded,
                            tooltip: 'Simpan Pesanan (Hold)',
                            onTap: () => _saveCurrentOrder(),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed:
                                  _isProcessing || blockedProducts.isNotEmpty
                                  ? null
                                  : () => _handlePaymentSubmit(settings),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _navyPrimary,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: const Color(
                                  0xFF94A3B8,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: _isProcessing
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 18,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Bayar ${formatCurrency(grandTotal)}',
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.2,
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
    return Scaffold(
      backgroundColor: _bg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: screen,
        ),
      ),
    );
  }

  Widget _buildPaymentMethodTab({
    required String label,
    required IconData icon,
  }) {
    final isSelected = _selectedPaymentMethod == label;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedPaymentMethod = label),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 38,
          decoration: BoxDecoration(
            color: isSelected ? _navyPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : _textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? Colors.white : _textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: _isProcessing ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: _navyPrimary, size: 22),
          ),
        ),
      ),
    );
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
            backgroundColor: AppTheme.success,
          ),
        );
      } on SavedOrderPersistenceException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage(error)),
            backgroundColor: AppTheme.error,
          ),
        );
      }
      return;
    }

    final tableController = TextEditingController();
    const quickPresets = [
      'Meja 1',
      'Meja 2',
      'Meja 3',
      'Meja 4',
      'Meja 5',
      'Takeaway',
      'Bungkus',
      'Ojol',
    ];

    final tableName = await showAdaptiveSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final currentText = tableController.text.trim();
            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 12,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              decoration: const BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: const Icon(
                            Icons.table_restaurant_rounded,
                            color: Color(0xFFB45309),
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Simpan Pesanan',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: _textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Tahan pesanan untuk dilanjutkan nanti',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: Color(0xFF64748B),
                          ),
                          tooltip: 'Tutup',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Pilihan Cepat',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: quickPresets.map((preset) {
                        final isSelected = currentText == preset;
                        return InkWell(
                          onTap: () {
                            setModalState(() {
                              tableController.text = preset;
                              tableController.selection =
                                  TextSelection.fromPosition(
                                    TextPosition(offset: preset.length),
                                  );
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? _navyPrimary
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? _navyPrimary
                                    : const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Text(
                              preset,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12.5,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Nama Meja atau Pelanggan',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: tableController,
                      autofocus: false,
                      onChanged: (_) => setModalState(() {}),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: _textPrimary,
                      ),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.edit_note_rounded,
                          color: Color(0xFF64748B),
                          size: 20,
                        ),
                        suffixIcon: tableController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.clear_rounded,
                                  size: 18,
                                  color: Color(0xFF64748B),
                                ),
                                onPressed: () {
                                  setModalState(() {
                                    tableController.clear();
                                  });
                                },
                              )
                            : null,
                        hintText: 'contoh: Meja 3, Kak Budi, dll',
                        hintStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: Color(0xFF64748B),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFFCBD5E1),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFFCBD5E1),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: _navyPrimary,
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Jika dikosongkan, pesanan akan dinamai otomatis berdasarkan jam.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Batal',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: () {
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
                            icon: const Icon(
                              Icons.bookmark_add_rounded,
                              size: 18,
                            ),
                            label: const Text(
                              'Simpan Pesanan',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _navyPrimary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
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
            backgroundColor: AppTheme.success,
          ),
        );
      } on SavedOrderPersistenceException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage(error)),
            backgroundColor: AppTheme.error,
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
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text(
              'Pilih Jenis Struk Dicetak',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Cetak tagihan sementara untuk pelanggan atau tiket ke dapur',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                color: _textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: _border),
              ),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF9C3),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.request_quote_rounded,
                  color: Color(0xFFCA8A04),
                  size: 22,
                ),
              ),
              title: const Text(
                'Struk Tagihan (Bill)',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  color: _textPrimary,
                ),
              ),
              subtitle: const Text(
                'Rincian belanja dan total tagihan untuk pelanggan di meja',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11.5,
                  color: _textSecondary,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF94A3B8),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _printBill(settings, receiptType: 'Tagihan');
              },
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: _border),
              ),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE9FE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.soup_kitchen_rounded,
                  color: Color(0xFF7C3AED),
                  size: 22,
                ),
              ),
              title: const Text(
                'Tiket Pesanan Dapur',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  color: _textPrimary,
                ),
              ),
              subtitle: const Text(
                'Hanya nama menu dan catatan tanpa harga untuk koki atau barista',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11.5,
                  color: _textSecondary,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF94A3B8),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _printBill(settings, receiptType: 'Dapur');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _printBill(
    SettingsState settings, {
    String receiptType = 'Tagihan',
  }) async {
    final cart = ref.read(cartProvider);
    final subtotal = ref.read(cartTotalProvider);
    // Pajak dihitung langsung dari subtotal produk (tanpa dipotong diskon)
    final taxAmount = (settings.taxEnabled && !_isTaxExempt)
        ? (subtotal * (settings.taxRate / 100)).round()
        : 0;
    final totalAmount = subtotal - _discountAmount + taxAmount;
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
      totalAmount: totalAmount,
      paymentMethod: receiptType == 'Dapur' ? 'Pesanan Dapur' : 'Belum Lunas',
      cashierId: cashierName,
      createdAt: DateRange.nowJakarta(),
      subtotalAmount: subtotal,
      discountAmount: _discountAmount,
      taxAmount: taxAmount,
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
    int? changeAmount,
  }) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (ref.read(blockedCartProductIdsProvider).isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Keluarkan produk nonaktif sebelum membayar.'),
        ),
      );
      return;
    }
    final register = ref.read(selectedRegisterProvider).asData?.value;
    final activeShift = ref.read(activeShiftProvider).asData?.value;
    final blockReason = checkoutRegisterShiftBlockReason(
      register: register,
      shift: activeShift,
      userId: userId,
    );
    if (blockReason != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(blockReason), backgroundColor: AppTheme.error),
        );
      }
      return;
    }
    final cashierId = userId!;

    setState(() => _isProcessing = true);

    try {
      final cart = ref.read(cartProvider);
      final subtotal = ref.read(cartTotalProvider);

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

      // Server calculates tax based on stores.tax_rate
      // Calculate total payable (subtotal - discount + tax)
      final clientTaxAmount = (settings.taxEnabled && !_isTaxExempt)
          ? (subtotal * (settings.taxRate / 100)).round()
          : 0;
      final totalForServer = subtotal - _discountAmount + clientTaxAmount;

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
          changeAmount: changeAmount,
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
            backgroundColor: AppTheme.error,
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

  void _handlePaymentSubmit(SettingsState settings) {
    // Validate discount amount
    if (_discountAmount < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nominal diskon tidak boleh negatif'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    final cartTotal = ref.read(cartTotalProvider);
    if (_discountAmount > cartTotal) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nominal diskon tidak boleh lebih besar dari subtotal'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    // Validate tax exempt reason
    if (_isTaxExempt && _taxExemptReason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alasan bebas pajak wajib diisi'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    if (_selectedPaymentMethod == PaymentMethods.tunaiLabel) {
      // Pajak dihitung langsung dari subtotal produk (tanpa dipotong diskon)
      final taxAmount = (settings.taxEnabled && !_isTaxExempt)
          ? (cartTotal * (settings.taxRate / 100)).round()
          : 0;
      final total = cartTotal - _discountAmount + taxAmount;
      if (_receivedAmount < total) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nominal uang diterima kurang dari total tagihan'),
            backgroundColor: AppTheme.error,
          ),
        );
        return;
      }
      final changeAmount = _receivedAmount - total;
      _processPayment(
        PaymentMethods.tunaiLabel,
        settings,
        receivedAmount: _receivedAmount,
        changeAmount: changeAmount,
      );
    } else {
      final isEdc = _selectedPaymentMethod == PaymentMethods.edcLabel;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Konfirmasi Pembayaran',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: _textPrimary,
            ),
          ),
          content: Text(
            isEdc
                ? 'Apakah pelanggan sudah berhasil melakukan pembayaran via Mesin EDC?'
                : 'Apakah pelanggan sudah berhasil melakukan transfer bank?',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13.5,
              color: _textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(foregroundColor: _textSecondary),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _processPayment(_selectedPaymentMethod, settings);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _navyPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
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
