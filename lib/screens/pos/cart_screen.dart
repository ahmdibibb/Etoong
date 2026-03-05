import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/saved_order_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/transaction_service.dart';
import '../../models/transaction.dart';
import '../../models/transaction_item.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _isProcessing = false;
  String _selectedPaymentMethod = 'Tunai'; // 'Tunai' or 'QRIS'
  int _receivedAmount = 0;
  final _amountController = TextEditingController();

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

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle bar
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.textMuted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Pembayaran',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Icon(Icons.close, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Daftar Pesanan',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (cart.isNotEmpty)
                  GestureDetector(
                    onTap: () => ref.read(cartProvider.notifier).clear(),
                    child: const Text(
                      'Hapus Semua',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.error,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Cart items & Payment Section
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  if (cart.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.shopping_cart_outlined,
                              size: 64, color: AppTheme.textMuted),
                          SizedBox(height: 12),
                          Text('Keranjang kosong',
                              style: TextStyle(
                                  color: AppTheme.textMuted, fontSize: 16)),
                        ],
                      ),
                    ),
                  
                  if (cart.isNotEmpty)
                    // Items List
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: cart.length,
                      itemBuilder: (context, index) {
                        final item = cart[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.product.name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatCurrency(item.product.price),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Quantity controls
                            Row(
                              children: [
                                _qtyButton(
                                  Icons.remove,
                                  () => ref
                                      .read(cartProvider.notifier)
                                      .removeItem(item.product),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  child: Text(
                                    '${item.quantity}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                _qtyButton(
                                  Icons.add,
                                  () => ref
                                      .read(cartProvider.notifier)
                                      .addItem(item.product),
                                ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            SizedBox(
                              width: 90,
                              child: Text(
                                formatCurrency(item.subtotal),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  // Checkout info
                  if (cart.isNotEmpty) _buildCheckoutSection(cartTotal, settings),
                ],
              ),
            ),
          ),
          
          // Bottom Pay Button fixed
          if (cart.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              decoration: BoxDecoration(
                color: AppTheme.background,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      onPressed: _isProcessing ? null : () => _printBill(settings),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.5)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Icon(Icons.print, color: AppTheme.primary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      onPressed: _isProcessing ? null : () => _saveCurrentOrder(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(color: AppTheme.info.withValues(alpha: 0.5)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Icon(Icons.bookmark_add_outlined, color: AppTheme.info),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: ElevatedButton(
                      onPressed: _isProcessing ? null : () => _handlePaymentSubmit(settings),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.navyDark,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 56),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isProcessing
                          ? const SizedBox(
                              height: 24, width: 24,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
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
    );
  }

  Future<void> _saveCurrentOrder() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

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
      Navigator.pop(context); // Close the cart bottom sheet
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pesanan "$tableName" berhasil disimpan'),
          backgroundColor: AppTheme.success,
        ),
      );
    }
  }

  Widget _buildCheckoutSection(int subtotal, SettingsState settings) {
    final taxAmount = settings.taxEnabled ? (subtotal * (settings.taxRate / 100)).round() : 0;
    final total = subtotal + taxAmount;
    
    // Quick cash amounts logic
    final change = _receivedAmount - total;
    final isValid = _receivedAmount >= total;

    List<int> quickAmounts = [total];
    final denominations = [20000, 50000, 100000, 200000];
    for (var d in denominations) {
      if (d > total) quickAmounts.add(d);
    }
    quickAmounts = quickAmounts.take(4).toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Order Summary Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceDim,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _summaryRow('Subtotal', subtotal),
                if (settings.taxEnabled) ...[
                  const SizedBox(height: 8),
                  _summaryRow('${settings.taxName} (${settings.taxRate.toStringAsFixed(0)}%)', taxAmount),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      formatCurrency(total),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 24),
          const Text('Metode Pembayaran', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
          const SizedBox(height: 12),
          
          Row(
            children: [
              Expanded(
                child: _paymentButton(
                  'Tunai',
                  Icons.payments_outlined,
                  AppTheme.primary,
                  isSelected: _selectedPaymentMethod == 'Tunai',
                  onTap: () => setState(() => _selectedPaymentMethod = 'Tunai'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _paymentButton(
                  'QRIS',
                  Icons.qr_code_2,
                  AppTheme.info,
                  isSelected: _selectedPaymentMethod == 'QRIS',
                  onTap: () => setState(() => _selectedPaymentMethod = 'QRIS'),
                ),
              ),
            ],
          ),

          if (_selectedPaymentMethod == 'Tunai') ...[
            const SizedBox(height: 24),
            const Text('Uang Diterima', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
            const SizedBox(height: 12),
            
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF3F4F6), // Soft gray background matching screenshot
                contentPadding: const EdgeInsets.symmetric(vertical: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) {
                // Remove non-digit chars
                final rawString = val.replaceAll(RegExp(r'[^0-9]'), '');
                final rawInt = int.tryParse(rawString) ?? 0;
                
                setState(() {
                  _receivedAmount = rawInt;
                });

                // Format back to TextField while saving cursor position
                final formatted = _currencyFormatter.format(rawInt);
                _amountController.value = TextEditingValue(
                  text: formatted,
                  selection: TextSelection.collapsed(offset: formatted.length),
                );
              },
            ),
            
            const SizedBox(height: 16),
            Row(
              children: [20000, 50000, 100000].map((amount) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ElevatedButton(
                      onPressed: () => _updateAmount(amount),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF3F4F6),
                        foregroundColor: AppTheme.textPrimary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        '${amount ~/ 1000}rb',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => _updateAmount(total),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                  foregroundColor: AppTheme.primary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text('Uang Pas (${formatCurrency(total)})'),
              ),
            ),
            
            if (isValid && _receivedAmount > total)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Kembalian', style: TextStyle(color: AppTheme.success, fontWeight: FontWeight.w600)),
                      Text(formatCurrency(change),
                          style: const TextStyle(color: AppTheme.success, fontWeight: FontWeight.w700, fontSize: 16)),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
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
      // Custom confirmation dialog for EDC/QRIS
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Konfirmasi Pembayaran'),
          content: const Text('Apakah pelanggan sudah berhasil melakukan pembayaran via QRIS/EDC?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(foregroundColor: AppTheme.textSecondary),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _processPayment('QRIS', settings);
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

  Widget _summaryRow(String label, int value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.textSecondary,
          ),
        ),
        Text(
          formatCurrency(value),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _qtyButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppTheme.surfaceDim,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppTheme.border),
        ),
        child: Icon(icon, size: 16, color: AppTheme.textSecondary),
      ),
    );
  }

  Widget _paymentButton(String method, IconData icon, Color color,
      {bool isSelected = false, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: _isProcessing ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.border,
              width: 1),
        ),
        child: _isProcessing && isSelected
            ? const Center(
                child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.primary,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Icon with small container
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary : AppTheme.surfaceDim,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon,
                        size: 16,
                        color: isSelected ? Colors.white : AppTheme.textSecondary),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    method,
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _printBill(SettingsState settings) async {
    final cart = ref.read(cartProvider);
    final subtotal = ref.read(cartTotalProvider);
    final taxAmount = settings.taxEnabled ? (subtotal * (settings.taxRate / 100)).round() : 0;
    final totalAmount = subtotal + taxAmount;
    
    // Create a dummy transaction for printing the bill target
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

    _showReceiptDialog(context, dummyTransaction, '-', settings, isBill: true);
  }

  Future<void> _processPayment(String method, SettingsState settings, {int? receivedAmount, int? changeAmount}) async {
    setState(() => _isProcessing = true);

    try {
      final cart = ref.read(cartProvider);
      final cartTotal = ref.read(cartTotalProvider);
      final userId = ref.read(currentUserProvider)?.id;

      if (userId == null) return;

      // Generate invoice number
      final now = DateTime.now();
      final invoiceNumber =
          'INV-${DateFormat('yyyyMMdd-HHmmss').format(now)}';

      // Prepare items
      final items = cart.map((cartItem) => {
            'product_id': cartItem.product.id,
            'product_name': cartItem.product.name,
            'product_price': cartItem.product.price,
            'quantity': cartItem.quantity,
            'subtotal': cartItem.subtotal,
          }).toList();

      // Map to backend expected values
      final backendMethod = method == 'Tunai' ? 'Cash' : 'EDC';

      final taxAmount = settings.taxEnabled ? (cartTotal * (settings.taxRate / 100)).round() : 0;
      final totalAmountWithTax = cartTotal + taxAmount;

      final transactionService = TransactionService();
      final transaction = await transactionService.createTransaction(
        invoiceNumber: invoiceNumber,
        totalAmount: totalAmountWithTax,
        paymentMethod: backendMethod,
        cashierId: userId,
        items: items,
      );

      // Clear cart
      ref.read(cartProvider.notifier).clear();

      // Refresh dashboard data
      ref.invalidate(todayTransactionsProvider);
      ref.invalidate(dailySalesProvider);

      if (mounted) {
        Navigator.pop(context); // Close bottom sheet
        _showReceiptDialog(context, transaction, method, settings, receivedAmount: receivedAmount, changeAmount: changeAmount);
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

  void _showReceiptDialog(
      BuildContext context, Transaction transaction, String method, SettingsState settings, {int? receivedAmount, int? changeAmount, bool isBill = false}) {
    
    final int subtotal = transaction.items.fold<int>(0, (sum, item) => sum + item.subtotal);
    final int taxAmount = transaction.totalAmount - subtotal;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            // AppBar replacement
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 16),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.black87),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isBill ? 'Tampilan Struk Tagihan' : 'Tampilan Struk Pembayaran',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
            
            // Receipt Content
            Expanded(
              child: Container(
                color: const Color(0xFFF7F8FA), // Light background behind receipt
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header
                        Text(
                          settings.storeName.isNotEmpty ? settings.storeName : 'Kedai Kopi Rahasia',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        if (settings.storeAddress.isNotEmpty)
                          Text(
                            settings.storeAddress,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                              height: 1.4,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        if (settings.storePhone.isNotEmpty)
                          Text(
                            settings.storePhone,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        
                        const SizedBox(height: 20),
                        const _CustomDashedDivider(),
                        const SizedBox(height: 16),
                        
                        Text(
                          isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: Colors.black87,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        
                        // Transaction Info
                        _MockupReceiptRow('Metode Pembayaran', isBill ? '-' : method),
                        const SizedBox(height: 8),
                        _MockupReceiptRow('No. Pesanan', isBill ? '-' : transaction.invoiceNumber),
                        const SizedBox(height: 8),
                        _MockupReceiptRow(isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar', DateFormat('dd MMM yyyy, HH:mm').format(transaction.createdAt.toLocal())),
                        const SizedBox(height: 8),
                        // Assuming current user is cashier, name not easily available here, hardcode to User/Kasir for now
                        const _MockupReceiptRow('Nama Kasir', 'Kasir'),
                        
                        const SizedBox(height: 16),
                        const _CustomDashedDivider(),
                        const SizedBox(height: 16),
                        
                        // Items
                        ...transaction.items.map((item) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.quantity}x ',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.productName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    // Placeholder for variants if we had them
                                    // Text('Varian...', style: TextStyle(fontSize: 11, color: Colors.black45)),
                                  ],
                                ),
                              ),
                              Text(
                                formatCurrency(item.subtotal),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        )),
                        
                        const SizedBox(height: 4),
                        const _CustomDashedDivider(),
                        const SizedBox(height: 16),
                        
                        // Subtotals
                        _MockupReceiptRow('Subtotal', formatCurrency(subtotal)),
                        const SizedBox(height: 8),
                        // Pajak
                        if (taxAmount > 0) ...[
                          _MockupReceiptRow(
                            'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
                            formatCurrency(taxAmount),
                          ),
                          const SizedBox(height: 8),
                        ],
                        
                        const SizedBox(height: 8),
                        const _CustomDashedDivider(),
                        const SizedBox(height: 16),
                        
                        // Grand Total
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                            Text(
                              formatCurrency(transaction.totalAmount),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        
                        if (!isBill && method == 'Tunai' && receivedAmount != null && changeAmount != null) ...[
                          const SizedBox(height: 12),
                          _MockupReceiptRow('Tunai', formatCurrency(receivedAmount)),
                          const SizedBox(height: 8),
                          _MockupReceiptRow('Kembalian', formatCurrency(changeAmount)),
                        ],
                        
                        const SizedBox(height: 24),
                        const _CustomDashedDivider(),
                        const SizedBox(height: 20),
                        
                        // Footer
                        const Text(
                          'Terima kasih atas pembelian Anda',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.black87,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Kedai Kopi Rahasia',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                            color: Colors.orange,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            
            // Native Action Buttons
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        _printReceipt(transaction, settings, method,
                            receivedAmount: receivedAmount, changeAmount: changeAmount, isBill: isBill);
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        side: const BorderSide(color: AppTheme.primary),
                      ),
                      child: const Text('Cetak Struk', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Selesai', style: TextStyle(fontWeight: FontWeight.w600)),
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

  Future<void> _printReceipt(Transaction transaction, SettingsState settings, String method,
      {int? receivedAmount, int? changeAmount, bool isBill = false}) async {
    
    final int subtotal = transaction.items.fold<int>(0, (sum, item) => sum + item.subtotal);
    final int taxAmount = transaction.totalAmount - subtotal;

    // Route to Bluetooth Printer if configured
    if (settings.printerMacAddress != null && settings.printerMacAddress!.isNotEmpty) {
      await _printBluetooth(transaction, settings, method, subtotal, taxAmount, receivedAmount: receivedAmount, changeAmount: changeAmount, isBill: isBill);
      return;
    }

    // Fallback to System PDF Print
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (pw.Context context) {
          pw.Widget pdfRow(String label, String value, {bool isBold = false}) {
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    label,
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                      fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                    ),
                  ),
                  pw.Text(
                    value,
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.black,
                      fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                    ),
                  ),
                ],
              ),
            );
          }

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Center(
                child: pw.Text(
                  settings.storeName.isNotEmpty ? settings.storeName : 'Kedai Kopi Rahasia',
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
                ),
              ),
              if (settings.storeAddress.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    settings.storeAddress,
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (settings.storePhone.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    settings.storePhone,
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                  ),
                ),
              
              pw.SizedBox(height: 12),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed, color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              pw.Center(
                child: pw.Text(
                  isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN',
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, letterSpacing: 1.2),
                ),
              ),
              pw.SizedBox(height: 8),

              // Info
              pdfRow('Metode Pembayaran', isBill ? '-' : method, isBold: true),
              pdfRow('No. Pesanan', isBill ? '-' : transaction.invoiceNumber, isBold: true),
              pdfRow(isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar', DateFormat('dd MMM yyyy, HH:mm').format(transaction.createdAt.toLocal()), isBold: true),
              pdfRow('Nama Kasir', 'Kasir', isBold: true),
              
              pw.SizedBox(height: 4),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed, color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              // Items
              ...transaction.items.map((item) => pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 4),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(
                          child: pw.Text('${item.quantity}x ${item.productName}',
                              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Text(formatCurrency(item.subtotal),
                            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  )),

              pw.SizedBox(height: 4),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed, color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              // Subtotal and Tax
              pdfRow('Subtotal', formatCurrency(subtotal), isBold: true),
              if (taxAmount > 0) 
                 pdfRow('Pajak (${settings.taxRate.toStringAsFixed(0)}%)', formatCurrency(taxAmount), isBold: true),

              pw.SizedBox(height: 4),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed, color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              // Totals
              pdfRow('Total', formatCurrency(transaction.totalAmount), isBold: true),

              if (!isBill && method == 'Tunai' && receivedAmount != null && changeAmount != null) ...[
                pw.SizedBox(height: 8),
                pdfRow('Tunai', formatCurrency(receivedAmount)),
                pdfRow('Kembalian', formatCurrency(changeAmount)),
              ],

              pw.SizedBox(height: 16),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed, color: PdfColors.grey400),
              pw.SizedBox(height: 16),
              
              pw.Center(
                child: pw.Text('Terima kasih atas pembelian Anda',
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
              ),
              pw.SizedBox(height: 4),
              pw.Center(
                child: pw.Text('Kedai Kopi Rahasia',
                    style: pw.TextStyle(
                      fontSize: 14, 
                      fontWeight: pw.FontWeight.bold, 
                      fontStyle: pw.FontStyle.italic,
                      color: PdfColors.orange
                    )),
              ),
              pw.SizedBox(height: 12),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Receipt_${transaction.invoiceNumber}',
    );
  }

  Future<void> _printBluetooth(Transaction transaction, SettingsState settings, String method, int subtotal, int taxAmount,
      {int? receivedAmount, int? changeAmount, bool isBill = false}) async {
    BlueThermalPrinter bluetooth = BlueThermalPrinter.instance;
    await Permission.bluetooth.request();
    await Permission.bluetoothScan.request();
    await Permission.bluetoothConnect.request();
    await Permission.location.request();

    bool? isConnected = await bluetooth.isConnected;
    
    if (isConnected != true) {
      try {
        await bluetooth.connect(BluetoothDevice(settings.printerName ?? '', settings.printerMacAddress!));
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal connect ke printer Bluetooth: $e')));
        }
        return;
      }
    }

    // Helper for 32 chars width padding (Standard 58mm POS printer)
    String padLeftRight(String left, String right) {
      int space = 32 - left.length - right.length;
      if (space > 0) return left + (' ' * space) + right;
      return '$left $right';
    }

    String storeName = settings.storeName.isNotEmpty ? settings.storeName : 'Kedai Kopi Rahasia';
    
    bluetooth.printCustom(storeName, 2, 1); // Size 2, Center
    if (settings.storeAddress.isNotEmpty) bluetooth.printCustom(settings.storeAddress, 0, 1);
    if (settings.storePhone.isNotEmpty) bluetooth.printCustom(settings.storePhone, 0, 1);
    
    bluetooth.printNewLine();
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN', 1, 1); // Bold Center
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(padLeftRight('Metode Pembayaran', isBill ? '-' : method), 0, 0);
    bluetooth.printCustom(padLeftRight('No. Pesanan', isBill ? '-' : transaction.invoiceNumber), 0, 0);
    bluetooth.printCustom(padLeftRight(isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar', DateFormat('dd MMM yyyy, HH:mm').format(transaction.createdAt.toLocal())), 0, 0);
    bluetooth.printCustom(padLeftRight('Nama Kasir', 'Kasir'), 0, 0);
    
    bluetooth.printCustom("--------------------------------", 0, 1);
    
    for (var item in transaction.items) {
      String line = padLeftRight('${item.quantity}x ${item.productName}', formatCurrency(item.subtotal));
      bluetooth.printCustom(line, 0, 0); // Normal
    }
    
    bluetooth.printCustom("--------------------------------", 0, 1);
    
    bluetooth.printCustom(padLeftRight('Subtotal', formatCurrency(subtotal)), 1, 0);
    if (taxAmount > 0) {
      bluetooth.printCustom(padLeftRight('Pajak (${settings.taxRate.toStringAsFixed(0)}%)', formatCurrency(taxAmount)), 1, 0);
    }
    
    bluetooth.printCustom("--------------------------------", 0, 1);
    
    bluetooth.printCustom(padLeftRight('Total', formatCurrency(transaction.totalAmount)), 1, 0); // Bold
    
    if (!isBill && method == 'Tunai' && receivedAmount != null && changeAmount != null) {
      bluetooth.printNewLine();
      bluetooth.printCustom(padLeftRight('Tunai', formatCurrency(receivedAmount)), 0, 0);
      bluetooth.printCustom(padLeftRight('Kembalian', formatCurrency(changeAmount)), 0, 0);
    }
    
    bluetooth.printNewLine();
    bluetooth.printCustom("Terima kasih atas pembelian Anda", 0, 1);
    bluetooth.printCustom("Kedai Kopi Rahasia", 1, 1); // Bold Center
    bluetooth.printNewLine();
    bluetooth.printNewLine();
    bluetooth.paperCut();
    
    // Attempt disconnect (optional, but good practice to free up standard bluetooth stream)
    await bluetooth.disconnect();
  }
}

class _MockupReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  const _MockupReceiptRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black54,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }
}

class _CustomDashedDivider extends StatelessWidget {
  const _CustomDashedDivider();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final boxWidth = constraints.constrainWidth();
        const dashWidth = 6.0;
        const dashHeight = 1.0;
        final dashCount = (boxWidth / (2 * dashWidth)).floor();
        return Flex(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          direction: Axis.horizontal,
          children: List.generate(dashCount, (_) {
            return const SizedBox(
              width: dashWidth,
              height: dashHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.black26),
              ),
            );
          }),
        );
      },
    );
  }
}



