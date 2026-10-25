import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart';
import '../../config/app_constants.dart';
import '../../utils/currency_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';

import 'widgets/cart_item_tile.dart';
import '../../providers/saved_order_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../../utils/date_range.dart';
import '../../services/receipt_service.dart';
import '../../models/transaction.dart';
import '../../models/transaction_item.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _isProcessing = false;
  String _selectedPaymentMethod = PaymentMethods.tunaiLabel;
  int _receivedAmount = 0;
  final _amountController = TextEditingController();

  // Phase 3: Discount and Tax Exempt
  int _discountAmount = 0;
  final _discountController = TextEditingController();
  bool _isTaxExempt = false;
  String _taxExemptReason = '';
  final _taxExemptReasonController = TextEditingController();

  // Light Theme palette
  static const Color _bg = Color(0xFFF7F9FB);
  static const Color _textPrimary = Color(0xFF1A2B48);
  static const Color _textSecondary = Color(0xFF6B7280);
  static const Color _accent = Color(0xFF1A2B48);
  static const Color _panelBg = Colors.white;
  static const Color _panelBorder = Color(0xFFE5E7EB);
  static const Color _iconBtnBg = Color(
    0xFFE0E7FF,
  ); // light blue for active elements
  static const Color _payBtnBg = Color(0xFF1A2B48);
  static const Color _payBtnText = Colors.white;

  @override
  void dispose() {
    _amountController.dispose();
    _discountController.dispose();
    _taxExemptReasonController.dispose();
    super.dispose();
  }

  final _currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  void _updateAmount(int amount) {
    setState(() {
      _receivedAmount = amount;
      _amountController.text = _currencyFormatter.format(amount);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final cartTotal = ref.watch(cartTotalProvider);
    final settings = ref.watch(settingsProvider);

    // Pajak dihitung langsung dari subtotal produk (tanpa dipotong diskon)
    final taxAmount = (settings.taxEnabled && !_isTaxExempt)
        ? (cartTotal * (settings.taxRate / 100)).round()
        : 0;
    final grandTotal = cartTotal - _discountAmount + taxAmount;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Pembayaran',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: _panelBorder, height: 1),
        ),
        actions: [
          if (cart.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: OutlinedButton(
                onPressed: () => ref.read(cartProvider.notifier).clear(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(
                    0xFFef4444,
                  ), // Subtly deeper red for erase
                  side: const BorderSide(color: _panelBorder),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 0,
                  ),
                  minimumSize: const Size(0, 28),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text('Hapus Semua'),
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
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shopping_cart_outlined,
                            size: 64,
                            color: _textSecondary,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Keranjang kosong',
                            style: TextStyle(
                              color: _textSecondary,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: cart.length,
                      separatorBuilder: (context, index) =>
                          Divider(color: _panelBorder, height: 24),
                      itemBuilder: (context, index) {
                        final item = cart[index];
                        return CartItemTile(
                          item: item,
                          onAdd: () => ref
                              .read(cartProvider.notifier)
                              .addItem(item.product),
                          onRemove: () => ref
                              .read(cartProvider.notifier)
                              .removeItem(item.product),
                        );
                      },
                    ),
            ),

            // ─── BOTTOM FIXED PANEL ───
            if (cart.isNotEmpty)
              Container(
                decoration: const BoxDecoration(
                  color: _panelBg,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border(top: BorderSide(color: _panelBorder)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black38,
                      blurRadius: 6,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // PAYMENT METHODS EXPANSION (Adjusted elegantly to fit the request)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _panelBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _selectedPaymentMethod =
                                      PaymentMethods.tunaiLabel,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        _selectedPaymentMethod ==
                                            PaymentMethods.tunaiLabel
                                        ? _iconBtnBg
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Tunai',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight:
                                          _selectedPaymentMethod ==
                                              PaymentMethods.tunaiLabel
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color:
                                          _selectedPaymentMethod ==
                                              PaymentMethods.tunaiLabel
                                          ? _accent
                                          : _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _selectedPaymentMethod =
                                      PaymentMethods.edcLabel,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        _selectedPaymentMethod ==
                                            PaymentMethods.edcLabel
                                        ? _iconBtnBg
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'EDC',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight:
                                          _selectedPaymentMethod ==
                                              PaymentMethods.edcLabel
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color:
                                          _selectedPaymentMethod ==
                                              PaymentMethods.edcLabel
                                          ? _accent
                                          : _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _selectedPaymentMethod =
                                      PaymentMethods.transferLabel,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        _selectedPaymentMethod ==
                                            PaymentMethods.transferLabel
                                        ? _iconBtnBg
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Transfer',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight:
                                          _selectedPaymentMethod ==
                                              PaymentMethods.transferLabel
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color:
                                          _selectedPaymentMethod ==
                                              PaymentMethods.transferLabel
                                          ? _accent
                                          : _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (_selectedPaymentMethod == PaymentMethods.tunaiLabel)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 42,
                                child: TextField(
                                  controller: _amountController,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: _textPrimary,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Uang diterima',
                                    hintStyle: const TextStyle(
                                      color: _textSecondary,
                                      fontSize: 13,
                                    ),
                                    filled: true,
                                    fillColor: _bg,
                                    contentPadding: EdgeInsets.zero,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide.none,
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
                                  foregroundColor: _accent,
                                  side: const BorderSide(color: _panelBorder),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: const Text('Pas'),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // ─── DISCOUNT FIELD (Phase 3) ───
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: SizedBox(
                        height: 42,
                        child: TextField(
                          controller: _discountController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: _textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Diskon transaksi (opsional)',
                            hintStyle: const TextStyle(
                              color: _textSecondary,
                              fontSize: 13,
                            ),
                            filled: true,
                            fillColor: _bg,
                            contentPadding: EdgeInsets.zero,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (val) {
                            final rawString = val.replaceAll(
                              RegExp(r'[^0-9]'),
                              '',
                            );
                            final rawInt = int.tryParse(rawString) ?? 0;
                            setState(() => _discountAmount = rawInt);
                            final formatted = _currencyFormatter.format(rawInt);
                            _discountController.value = TextEditingValue(
                              text: formatted,
                              selection: TextSelection.collapsed(
                                offset: formatted.length,
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    // ─── TAX EXEMPT SWITCH (Phase 3) ───
                    if (settings.taxEnabled)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _isTaxExempt
                                ? const Color(0xFFD6EBF4)
                                : _bg, // Light blue when active
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _panelBorder),
                          ),
                          child: SwitchListTile(
                            value: _isTaxExempt,
                            onChanged: (val) {
                              setState(() {
                                _isTaxExempt = val;
                                if (!val) {
                                  _taxExemptReason = '';
                                  _taxExemptReasonController.clear();
                                }
                              });
                            },
                            title: const Text(
                              'Bebas pajak',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              _isTaxExempt
                                  ? 'Transaksi tidak dikenakan pajak'
                                  : 'Pajak akan dihitung otomatis',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _textSecondary,
                              ),
                            ),
                            activeThumbColor: const Color(
                              0xFF1A7A8A,
                            ), // Dark blue/teal from design
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            dense: true,
                          ),
                        ),
                      ),

                    // ─── TAX EXEMPT REASON (Phase 3) ───
                    if (settings.taxEnabled && _isTaxExempt)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: SizedBox(
                          height: 42,
                          child: TextField(
                            controller: _taxExemptReasonController,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: _textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Alasan bebas pajak (wajib diisi)',
                              hintStyle: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                              ),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: Color(0xFF1A7A8A),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: Color(0xFF1A7A8A),
                                  width: 2,
                                ),
                              ),
                            ),
                            onChanged: (val) {
                              setState(() => _taxExemptReason = val.trim());
                            },
                          ),
                        ),
                      ),

                    // TOTALS SECTION
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        children: [
                          // Subtotal
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Subtotal',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFFD1D5DB),
                                ),
                              ),
                              Text(
                                formatCurrency(cartTotal),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: _textPrimary,
                                ),
                              ),
                            ],
                          ),

                          // Discount (if any)
                          if (_discountAmount > 0) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Diskon',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Color(
                                      0xFFfbbf24,
                                    ), // Orange/warning color
                                  ),
                                ),
                                Text(
                                  '- ${formatCurrency(_discountAmount)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFFfbbf24),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          // Tax (if enabled and not exempt)
                          if (taxAmount > 0) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(
                                      0xFF4AACCF,
                                    ), // Light blue from design
                                  ),
                                ),
                                Text(
                                  '+ ${formatCurrency(taxAmount)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF4AACCF),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          // Tax exempt badge (if exempt)
                          if (settings.taxEnabled && _isTaxExempt) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.info_outline,
                                      size: 14,
                                      color: Color(0xFF1A7A8A),
                                    ),
                                    const SizedBox(width: 4),
                                    const Text(
                                      'Bebas pajak',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF1A7A8A),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                const Text(
                                  'Rp 0',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF1A7A8A),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Kembalian',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (_selectedPaymentMethod ==
                                          PaymentMethods.tunaiLabel &&
                                      _receivedAmount >= grandTotal)
                                    Text(
                                      formatCurrency(
                                        _receivedAmount - grandTotal,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: _textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  if (_selectedPaymentMethod ==
                                      PaymentMethods.tunaiLabel)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: Text(
                                        formatCurrency(_receivedAmount),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: _textSecondary,
                                        ),
                                      ),
                                    ),
                                  Text(
                                    formatCurrency(grandTotal),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ACTIONS SECTION
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Row(
                        children: [
                          _actionBtn(
                            Icons.print_outlined,
                            () => _showPrintOptions(settings),
                          ),
                          const SizedBox(width: 12),
                          _actionBtn(
                            Icons.bookmark_border,
                            () => _saveCurrentOrder(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _isProcessing
                                  ? null
                                  : () => _handlePaymentSubmit(settings),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _payBtnBg,
                                foregroundColor: _payBtnText,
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
                                      height: 24,
                                      width: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _payBtnText,
                                      ),
                                    )
                                  : const Text(
                                      'Bayar',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _actionBtn(IconData icon, VoidCallback onTap) {
    return Container(
      decoration: BoxDecoration(
        color: _iconBtnBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF475569)),
      ),
      child: IconButton(
        onPressed: _isProcessing ? null : onTap,
        icon: Icon(icon, color: _accent, size: 22),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(), // To remove default padding
      ),
    );
  }

  Future<void> _saveCurrentOrder() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    final activeId = ref.read(activeSavedOrderIdProvider);
    if (activeId != null) {
      ref.read(savedOrdersProvider.notifier).updateOrder(activeId, cart);
      ref.read(cartProvider.notifier).clear();
      ref.read(activeSavedOrderIdProvider.notifier).set(null);
      ref.read(activeSavedOrderNameProvider.notifier).set(null);
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesanan berhasil diperbarui'),
          backgroundColor: AppTheme.success,
        ),
      );
      return;
    }

    final tableController = TextEditingController();
    final tableName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.table_restaurant, color: AppTheme.primary),
            SizedBox(width: 8),
            Text(
              'Simpan Pesanan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan nama meja atau pelanggan:',
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tableController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'contoh: Meja 3, Budi, dll',
                filled: true,
                fillColor: AppTheme.surfaceDim,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.primary,
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.textSecondary,
            ),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = tableController.text.trim();
              if (name.isEmpty) {
                Navigator.pop(
                  ctx,
                  'Pesanan ${DateFormat('HH:mm').format(DateTime.now())}',
                );
              } else {
                Navigator.pop(ctx, name);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (tableName != null && mounted) {
      ref.read(savedOrdersProvider.notifier).saveOrder(tableName, cart);
      ref.read(cartProvider.notifier).clear();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pesanan "$tableName" berhasil disimpan'),
          backgroundColor: AppTheme.success,
        ),
      );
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

    showModalBottomSheet(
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
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Cetak tagihan sementara untuk pelanggan atau tiket ke dapur',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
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
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              subtitle: const Text(
                'Rincian belanja & total tagihan untuk pelanggan di meja',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
              trailing: const Icon(
                Icons.chevron_right,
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
                horizontal: 12,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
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
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              subtitle: const Text(
                'Hanya nama menu & catatan tanpa harga untuk koki/barista',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
              trailing: const Icon(
                Icons.chevron_right,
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

    final dummyTransaction = Transaction(
      id: receiptType == 'Dapur' ? 'kitchen_order' : 'bill',
      invoiceNumber: receiptType == 'Dapur' ? 'DAPUR #04' : '-',
      totalAmount: totalAmount,
      paymentMethod: receiptType == 'Dapur' ? 'Pesanan Dapur' : '-',
      cashierId: 'Kasir',
      createdAt: DateTime.now(),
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
      receiptType == 'Dapur' ? 'Pesanan Dapur' : '-',
      settings,
      isBill: receiptType == 'Tagihan',
      receiptType: receiptType,
    );
  }

  Future<void> _processPayment(
    String method,
    SettingsState settings, {
    int? receivedAmount,
    int? changeAmount,
  }) async {
    setState(() => _isProcessing = true);

    try {
      final cart = ref.read(cartProvider);
      final subtotal = ref.read(cartTotalProvider);
      final userId = ref.read(currentUserProvider)?.id;

      if (userId == null) {
        if (mounted) {
          setState(() => _isProcessing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Sesi login telah berakhir. Silakan login ulang.'),
              backgroundColor: AppTheme.error,
            ),
          );
        }
        return;
      }

      final now = DateTime.now();
      final invoiceNumber = 'INV-${DateFormat('yyyyMMdd-HHmmss').format(now)}';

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

      // Server menghitung pajak sendiri berdasarkan stores.tax_rate.
      // Server memvalidasi: p_total_amount == subtotal_items - discount.
      // Jadi kirim subtotal setelah diskon (sebelum pajak).
      final totalForServer = subtotal - _discountAmount;

      final transactionService = ref.read(transactionServiceProvider);
      final transaction = await transactionService.createTransaction(
        invoiceNumber: invoiceNumber,
        totalAmount: totalForServer,
        paymentMethod: backendMethod,
        cashierId: userId,
        items: items,
        discountAmount: _discountAmount,
        isTaxExempt: _isTaxExempt,
        taxExemptReason: _isTaxExempt ? _taxExemptReason : null,
      );

      ref.read(cartProvider.notifier).clear();

      final activeId = ref.read(activeSavedOrderIdProvider);
      if (activeId != null) {
        ref.read(savedOrdersProvider.notifier).deleteOrder(activeId);
        ref.read(activeSavedOrderIdProvider.notifier).set(null);
        ref.read(activeSavedOrderNameProvider.notifier).set(null);
      }

      ref.invalidate(todayTransactionsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(dailySalesProvider);
      ref.invalidate(todayStatsProvider);
      ref.invalidate(reportDataProvider);
      ref.invalidate(
        dailySummaryProvider(DateRange.startOfDay(DateRange.nowJakarta())),
      );
      ref.invalidate(recentSummariesProvider(30));

      if (mounted) {
        Navigator.pop(context);
        final clientTaxAmount = (settings.taxEnabled && !_isTaxExempt)
            ? (subtotal * (settings.taxRate / 100)).round()
            : 0;
        final clientTotalAmount = subtotal - _discountAmount + clientTaxAmount;
        final displayTransaction =
            (transaction.taxAmount == null || transaction.taxAmount == 0) &&
                clientTaxAmount > 0
            ? Transaction(
                id: transaction.id,
                invoiceNumber: transaction.invoiceNumber,
                totalAmount: clientTotalAmount,
                paymentMethod: transaction.paymentMethod,
                cashierId: transaction.cashierId,
                createdAt: transaction.createdAt,
                items: transaction.items,
                subtotalAmount: transaction.subtotalAmount ?? subtotal,
                discountAmount: transaction.discountAmount > 0
                    ? transaction.discountAmount
                    : _discountAmount,
                taxAmount: clientTaxAmount,
                status: transaction.status,
                isTaxExempt: transaction.isTaxExempt,
                taxExemptReason: transaction.taxExemptReason,
                voidedAt: transaction.voidedAt,
                voidedBy: transaction.voidedBy,
                voidReason: transaction.voidReason,
              )
            : transaction;

        ReceiptService.showReceiptDialog(
          context,
          displayTransaction,
          method,
          settings,
          receivedAmount: receivedAmount,
          changeAmount: changeAmount,
          receiptType: 'Pembayaran',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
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
    // Phase 3: Validate discount amount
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

    // Phase 3: Validate tax exempt reason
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
          title: const Text('Konfirmasi Pembayaran'),
          content: Text(
            isEdc
                ? 'Apakah pelanggan sudah berhasil melakukan pembayaran via Mesin EDC?'
                : 'Apakah pelanggan sudah berhasil melakukan transfer?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.textSecondary,
              ),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _processPayment(_selectedPaymentMethod, settings);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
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
