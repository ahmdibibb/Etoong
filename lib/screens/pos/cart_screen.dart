import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/saved_order_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/transaction_service.dart';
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
  String _selectedPaymentMethod = 'Tunai'; // 'Tunai' or 'EDC'
  int _receivedAmount = 0;
  final _amountController = TextEditingController();

  // Light Theme palette
  static const Color _bg = Color(0xFFF7F9FB);
  static const Color _textPrimary = Color(0xFF1A2B48);
  static const Color _textSecondary = Color(0xFF6B7280);
  static const Color _accent = Color(0xFF1A2B48);
  static const Color _panelBg = Colors.white;
  static const Color _panelBorder = Color(0xFFE5E7EB);
  static const Color _iconBtnBg = Color(0xFFE0E7FF); // light blue for active elements
  static const Color _payBtnBg = Color(0xFF1A2B48);
  static const Color _payBtnText = Colors.white;

  @override
  void dispose() {
    _amountController.dispose();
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

    final taxAmount = settings.taxEnabled ? (cartTotal * (settings.taxRate / 100)).round() : 0;
    final grandTotal = cartTotal + taxAmount;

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
                  foregroundColor: const Color(0xFFef4444), // Subtly deeper red for erase
                  side: const BorderSide(color: _panelBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                  minimumSize: const Size(0, 28),
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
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
                          Icon(Icons.shopping_cart_outlined, size: 64, color: _textSecondary),
                          SizedBox(height: 12),
                          Text('Keranjang kosong', style: TextStyle(color: _textSecondary, fontSize: 16)),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: cart.length,
                      separatorBuilder: (context, index) => Divider(color: _panelBorder, height: 24),
                      itemBuilder: (context, index) {
                        final item = cart[index];
                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.product.name,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      letterSpacing: 0.2,
                                      fontWeight: FontWeight.w600,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatCurrency(item.product.price),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      color: _textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Item Total
                            Text(
                              formatCurrency(item.subtotal),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _textPrimary,
                              ),
                            ),
                            const SizedBox(width: 16),
                            // Quantity Controls aligned like mockup
                            Row(
                              children: [
                                _circularBtn(
                                  Icons.remove,
                                  () => ref.read(cartProvider.notifier).removeItem(item.product),
                                ),
                                Container(
                                  width: 24,
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${item.quantity}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                                _circularBtn(
                                  Icons.add,
                                  () => ref.read(cartProvider.notifier).addItem(item.product),
                                ),
                              ],
                            ),
                          ],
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
                                onTap: () => setState(() => _selectedPaymentMethod = 'Tunai'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _selectedPaymentMethod == 'Tunai' ? _iconBtnBg : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Tunai',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: _selectedPaymentMethod == 'Tunai' ? FontWeight.w600 : FontWeight.w500,
                                      color: _selectedPaymentMethod == 'Tunai' ? _accent : _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _selectedPaymentMethod = 'EDC'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _selectedPaymentMethod == 'EDC' ? _iconBtnBg : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'EDC',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: _selectedPaymentMethod == 'EDC' ? FontWeight.w600 : FontWeight.w500,
                                      color: _selectedPaymentMethod == 'EDC' ? _accent : _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _selectedPaymentMethod = 'Transfer'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _selectedPaymentMethod == 'Transfer' ? _iconBtnBg : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Transfer',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: _selectedPaymentMethod == 'Transfer' ? FontWeight.w600 : FontWeight.w500,
                                      color: _selectedPaymentMethod == 'Transfer' ? _accent : _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (_selectedPaymentMethod == 'Tunai')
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
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: _textPrimary),
                                  decoration: InputDecoration(
                                    hintText: 'Uang diterima',
                                    hintStyle: const TextStyle(color: _textSecondary, fontSize: 13),
                                    filled: true,
                                    fillColor: _bg,
                                    contentPadding: EdgeInsets.zero,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                                  ),
                                  onChanged: (val) {
                                    final rawString = val.replaceAll(RegExp(r'[^0-9]'), '');
                                    final rawInt = int.tryParse(rawString) ?? 0;
                                    setState(() => _receivedAmount = rawInt);
                                    final formatted = _currencyFormatter.format(rawInt);
                                    _amountController.value = TextEditingValue(
                                      text: formatted,
                                      selection: TextSelection.collapsed(offset: formatted.length),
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
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                child: const Text('Pas'),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // TOTALS SECTION
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(settings.taxEnabled ? 'Subtotal (+Pajak)' : 'Subtotal',
                                  style: const TextStyle(fontSize: 13, color: Color(0xFFD1D5DB))),
                              Text(formatCurrency(grandTotal),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _textPrimary)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Kembalian',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                                  if (_selectedPaymentMethod == 'Tunai' && _receivedAmount >= grandTotal)
                                    Text(
                                      formatCurrency(_receivedAmount - grandTotal),
                                      style: const TextStyle(fontSize: 13, color: _textSecondary),
                                    )
                                ],
                              ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  if (_selectedPaymentMethod == 'Tunai')
                                    Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: Text(
                                        formatCurrency(_receivedAmount),
                                        style: const TextStyle(fontSize: 13, color: _textSecondary),
                                      ),
                                    ),
                                  Text(
                                    formatCurrency(grandTotal),
                                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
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
                          _actionBtn(Icons.print_outlined, () => _printBill(settings)),
                          const SizedBox(width: 12),
                          _actionBtn(Icons.bookmark_border, () => _saveCurrentOrder()),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _isProcessing ? null : () => _handlePaymentSubmit(settings),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _payBtnBg,
                                foregroundColor: _payBtnText,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: _isProcessing
                                  ? const SizedBox(
                                      height: 24, width: 24,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: _payBtnText),
                                    )
                                  : const Text(
                                      'Bayar',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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

  Widget _circularBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.grey.shade500, width: 1),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 14, color: _accent),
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
      ref.read(activeSavedOrderIdProvider.notifier).state = null;
      ref.read(activeSavedOrderNameProvider.notifier).state = null;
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
            Text('Simpan Pesanan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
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
                   borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
             onPressed: () => Navigator.pop(ctx),
             style: TextButton.styleFrom(foregroundColor: AppTheme.textSecondary),
             child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
               final name = tableController.text.trim();
               if (name.isEmpty) {
                 Navigator.pop(ctx, 'Pesanan ${DateFormat('HH:mm').format(DateTime.now())}');
               } else {
                 Navigator.pop(ctx, name);
               }
            },
            style: ElevatedButton.styleFrom(
               backgroundColor: AppTheme.primary,
               foregroundColor: Colors.white,
               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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

  Future<void> _printBill(SettingsState settings) async {
    final cart = ref.read(cartProvider);
    final subtotal = ref.read(cartTotalProvider);
    final taxAmount = settings.taxEnabled ? (subtotal * (settings.taxRate / 100)).round() : 0;
    final totalAmount = subtotal + taxAmount;
    
    final dummyTransaction = Transaction(
      id: 'bill',
      invoiceNumber: '-',
      totalAmount: totalAmount,
      paymentMethod: '-',
      cashierId: 'bill',
      createdAt: DateTime.now(),
      items: cart.map((c) => TransactionItem(
        id: 'bill_item',
        transactionId: 'bill',
        productId: c.product.id,
        productName: c.product.name,
        productPrice: c.product.price,
        quantity: c.quantity,
        subtotal: c.subtotal,
      )).toList(),
    );

    ReceiptService.showReceiptDialog(context, dummyTransaction, '-', settings, isBill: true);
  }

  Future<void> _processPayment(String method, SettingsState settings, {int? receivedAmount, int? changeAmount}) async {
    setState(() => _isProcessing = true);

    try {
      final cart = ref.read(cartProvider);
      final subtotal = ref.read(cartTotalProvider);
      final userId = ref.read(currentUserProvider)?.id;

      if (userId == null) return;

      final now = DateTime.now();
      final invoiceNumber = 'INV-${DateFormat('yyyyMMdd-HHmmss').format(now)}';

      final items = cart.map((cartItem) => {
            'product_id': cartItem.product.id,
            'product_name': cartItem.product.name,
            'product_price': cartItem.product.price,
            'quantity': cartItem.quantity,
            'subtotal': cartItem.subtotal,
          }).toList();

      // Map UI payment method names to database-accepted values
      // DB constraint: transactions_payment_method_check accepts 'Cash', 'EDC', 'Transfer'
      final backendMethod = switch (method) {
        'Tunai' => 'Cash',
        'EDC' => 'EDC',
        'Transfer' => 'Transfer',
        _ => method,
      };

      final taxAmount = settings.taxEnabled ? (subtotal * (settings.taxRate / 100)).round() : 0;
      final totalAmountWithTax = subtotal + taxAmount;

      final transactionService = TransactionService();
      final transaction = await transactionService.createTransaction(
        invoiceNumber: invoiceNumber,
        totalAmount: totalAmountWithTax,
        paymentMethod: backendMethod,
        cashierId: userId,
        items: items,
      );

      ref.read(cartProvider.notifier).clear();

      final activeId = ref.read(activeSavedOrderIdProvider);
      if (activeId != null) {
        ref.read(savedOrdersProvider.notifier).deleteOrder(activeId);
        ref.read(activeSavedOrderIdProvider.notifier).state = null;
        ref.read(activeSavedOrderNameProvider.notifier).state = null;
      }

      ref.invalidate(todayTransactionsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(dailySalesProvider);
      ref.invalidate(todayStatsProvider);

      if (mounted) {
        Navigator.pop(context);
        ReceiptService.showReceiptDialog(context, transaction, method, settings, receivedAmount: receivedAmount, changeAmount: changeAmount);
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
    if (_selectedPaymentMethod == 'Tunai') {
      final subtotal = ref.read(cartTotalProvider);
      final taxAmount = settings.taxEnabled ? (subtotal * (settings.taxRate / 100)).round() : 0;
      final total = subtotal + taxAmount;
      if (_receivedAmount < total) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nominal uang diterima kurang dari total tagihan'), backgroundColor: AppTheme.error),
        );
        return;
      }
      final changeAmount = _receivedAmount - total;
      _processPayment('Tunai', settings, receivedAmount: _receivedAmount, changeAmount: changeAmount);
    } else {
      final isEdc = _selectedPaymentMethod == 'EDC';
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Konfirmasi Pembayaran'),
          content: Text(isEdc 
            ? 'Apakah pelanggan sudah berhasil melakukan pembayaran via Mesin EDC?'
            : 'Apakah pelanggan sudah berhasil melakukan transfer?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(foregroundColor: AppTheme.textSecondary),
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Ya, Sudah'),
            ),
          ],
        ),
      );
    }
  }
}
