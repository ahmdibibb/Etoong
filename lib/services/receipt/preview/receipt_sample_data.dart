import '../../../config/app_constants.dart';
import '../../../models/transaction.dart';
import '../../../models/transaction_item.dart';
import '../../../providers/settings_provider.dart';

/// Data contoh untuk pratinjau struk di layar Pengaturan.
///
/// Isinya dipindah apa adanya dari `showSampleReceiptDialog`, termasuk
/// `DateTime.now()`: tanggal contoh memang harus ikut waktu saat dialog dibuka,
/// jadi tidak boleh dikunci ke tanggal tetap.
///
/// Ketiga fungsi mengembalikan transaksi dengan id dan nomor invoice contoh
/// yang berbeda supaya mudah dikenali di layar.

/// Tiket pesanan dapur. Tanpa harga, karena tiket dapur tidak mencetak harga.
Transaction buildSampleDapurTransaction() {
  const items = [
    TransactionItem(
      id: 'sample-k1',
      transactionId: 'sample-kitchen-tx',
      productId: 'prod-1',
      productName: 'Kopi Susu Gula Aren (Less Sugar, Extra Ice)',
      productPrice: 18000,
      quantity: 2,
      subtotal: 36000,
    ),
    TransactionItem(
      id: 'sample-k2',
      transactionId: 'sample-kitchen-tx',
      productId: 'prod-2',
      productName: 'Nasi Goreng Spesial (Pedas Sedang, Telur Ceplok Matang)',
      productPrice: 28000,
      quantity: 1,
      subtotal: 28000,
    ),
    TransactionItem(
      id: 'sample-k3',
      transactionId: 'sample-kitchen-tx',
      productId: 'prod-3',
      productName: 'Matcha Latte Ice (No Whipped Cream)',
      productPrice: 22000,
      quantity: 1,
      subtotal: 22000,
    ),
    TransactionItem(
      id: 'sample-k4',
      transactionId: 'sample-kitchen-tx',
      productId: 'prod-4',
      productName: 'Kentang Goreng Keju (Saus Sambal Terpisah)',
      productPrice: 16000,
      quantity: 1,
      subtotal: 16000,
    ),
  ];

  return Transaction(
    id: 'sample-kitchen-tx',
    invoiceNumber: 'DAPUR #04',
    totalAmount: 102000,
    subtotalAmount: 102000,
    taxAmount: 0,
    discountAmount: 0,
    paymentMethod: 'Pesanan Dapur',
    cashierId: 'Budi Santoso',
    createdAt: DateTime.now(),
    items: items,
  );
}

/// Struk tagihan (belum lunas). Pajak mengikuti pengaturan toko yang aktif.
Transaction buildSampleTagihanTransaction(SettingsState settings) {
  const items = [
    TransactionItem(
      id: 'sample-b1',
      transactionId: 'sample-bill-tx',
      productId: 'prod-1',
      productName: 'Kopi Susu Gula Aren',
      productPrice: 18000,
      quantity: 2,
      subtotal: 36000,
    ),
    TransactionItem(
      id: 'sample-b2',
      transactionId: 'sample-bill-tx',
      productId: 'prod-2',
      productName: 'Nasi Goreng Spesial',
      productPrice: 28000,
      quantity: 1,
      subtotal: 28000,
    ),
    TransactionItem(
      id: 'sample-b3',
      transactionId: 'sample-bill-tx',
      productId: 'prod-3',
      productName: 'Matcha Latte Ice',
      productPrice: 22000,
      quantity: 1,
      subtotal: 22000,
    ),
    TransactionItem(
      id: 'sample-b4',
      transactionId: 'sample-bill-tx',
      productId: 'prod-4',
      productName: 'Kentang Goreng Keju',
      productPrice: 16000,
      quantity: 1,
      subtotal: 16000,
    ),
  ];

  const int subtotal = 102000;
  final int tax = settings.taxEnabled
      ? (subtotal * settings.taxRate / 100).round()
      : 0;
  final int total = subtotal + tax;

  return Transaction(
    id: 'sample-bill-tx',
    invoiceNumber: 'BILL/20261024/002',
    totalAmount: total,
    subtotalAmount: subtotal,
    taxAmount: tax,
    discountAmount: 0,
    paymentMethod: 'Belum Lunas',
    cashierId: 'Budi Santoso',
    createdAt: DateTime.now(),
    items: items,
  );
}

/// Struk pembayaran (lunas). Pajak mengikuti pengaturan toko yang aktif.
Transaction buildSamplePembayaranTransaction(SettingsState settings) {
  const items = [
    TransactionItem(
      id: 'sample-item-1',
      transactionId: 'sample-preview-tx',
      productId: 'prod-1',
      productName: 'Kopi Susu Gula Aren',
      productPrice: 18000,
      quantity: 2,
      subtotal: 36000,
    ),
    TransactionItem(
      id: 'sample-item-2',
      transactionId: 'sample-preview-tx',
      productId: 'prod-2',
      productName: 'Nasi Goreng Spesial',
      productPrice: 28000,
      quantity: 1,
      subtotal: 28000,
    ),
    TransactionItem(
      id: 'sample-item-3',
      transactionId: 'sample-preview-tx',
      productId: 'prod-3',
      productName: 'Matcha Latte Ice',
      productPrice: 22000,
      quantity: 1,
      subtotal: 22000,
    ),
    TransactionItem(
      id: 'sample-item-4',
      transactionId: 'sample-preview-tx',
      productId: 'prod-4',
      productName: 'Kentang Goreng Keju',
      productPrice: 16000,
      quantity: 1,
      subtotal: 16000,
    ),
  ];

  const int subtotal = 102000;
  final int tax = settings.taxEnabled
      ? (subtotal * settings.taxRate / 100).round()
      : 0;
  final int total = subtotal + tax;

  return Transaction(
    id: 'sample-preview-tx',
    invoiceNumber: 'INV/20261024/POS-0089',
    totalAmount: total,
    subtotalAmount: subtotal,
    taxAmount: tax,
    discountAmount: 0,
    paymentMethod: PaymentMethods.cashDb,
    cashierId: 'Budi Santoso',
    createdAt: DateTime.now(),
    items: items,
  );
}
