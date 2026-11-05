import '../../../config/permissions.dart';
import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/idempotency.dart';
import '../models/goods_receipt.dart';
import '../models/purchase_invoice.dart';
import '../models/supplier.dart';

/// Akses data pembelian: pemasok, faktur, dan penerimaan barang.
///
/// Semua penulisan memakai RPC server (SECURITY DEFINER) sehingga otorisasi
/// (`purchasing.manage` / `purchasing.receive`), validasi jumlah, dan
/// pencatatan ledger stok terjadi atomik di database.
class PurchasingRepository {
  final _client = SupabaseConfig.client;

  static const String _invoiceColumns =
      'id, invoice_number, supplier_id, invoice_date, due_date, status, '
      'subtotal, tax_amount, total_amount, notes, cancel_reason, '
      'cancelled_at, created_at';

  static const String _itemColumns =
      'id, invoice_id, product_id, description, quantity, unit_cost, '
      'received_quantity, subtotal, line_no, products(name)';

  static const String _receiptColumns =
      'id, receipt_number, invoice_id, status, received_at, notes, '
      'reversed_at, reversal_reason';

  // ── Pemasok ──────────────────────────────────────────────────────────────

  Future<List<Supplier>> fetchSuppliers({bool activeOnly = true}) async {
    try {
      var query = _client
          .from(SupaTables.suppliers)
          .select('id, name, phone, email, address, notes, is_active');
      if (activeOnly) query = query.eq('is_active', true);

      final rows = await query.order('name');
      return (rows as List)
          .map((json) => Supplier.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching suppliers',
        tag: 'PurchasingRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<Map<String, dynamic>> upsertSupplier({
    String? id,
    required String name,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    final response = await _client.rpc(
      'upsert_supplier',
      params: {
        'p_supplier_id': id,
        'p_name': name,
        'p_phone': phone,
        'p_email': email,
        'p_address': address,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  // ── Faktur pembelian ────────────────────────────────────────────────────

  Future<List<PurchaseInvoice>> fetchInvoices({
    String? status,
    int limit = 100,
  }) async {
    try {
      var query = _client
          .from(SupaTables.purchaseInvoices)
          .select(_invoiceColumns);
      if (status != null && status.isNotEmpty && status != 'all') {
        query = query.eq('status', status);
      }

      final rows = await query
          .order('invoice_date', ascending: false)
          .order('created_at', ascending: false)
          .limit(limit);
      return (rows as List)
          .map((json) => PurchaseInvoice.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching purchase invoices',
        tag: 'PurchasingRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<PurchaseInvoice> fetchInvoice(String invoiceId) async {
    try {
      final row = await _client
          .from(SupaTables.purchaseInvoices)
          .select(
            '$_invoiceColumns, suppliers(*), purchase_invoice_items($_itemColumns)',
          )
          .eq('id', invoiceId)
          .single();
      return PurchaseInvoice.fromJson(row);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching purchase invoice $invoiceId',
        tag: 'PurchasingRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Simpan faktur (buat baru bila `id` null). Baris item dikirim utuh;
  /// server menghitung subtotal & total sendiri dari `quantity * unit_cost`.
  Future<Map<String, dynamic>> saveInvoice({
    String? id,
    required String supplierId,
    required String invoiceNumber,
    required DateTime invoiceDate,
    DateTime? dueDate,
    String? notes,
    required List<Map<String, dynamic>> items,
  }) async {
    final response = await _client.rpc(
      'save_purchase_invoice',
      params: {
        'p_invoice_id': id,
        'p_supplier_id': supplierId,
        'p_invoice_number': invoiceNumber,
        'p_invoice_date': _dateParam(invoiceDate),
        'p_due_date': dueDate == null ? null : _dateParam(dueDate),
        'p_notes': notes,
        'p_items': items,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<void> cancelInvoice(String invoiceId, String reason) async {
    await _client.rpc(
      'cancel_purchase_invoice',
      params: {'p_invoice_id': invoiceId, 'p_reason': reason},
    );
  }

  // ── Penerimaan barang ───────────────────────────────────────────────────

  Future<List<GoodsReceipt>> fetchReceiptsForInvoice(String invoiceId) async {
    try {
      final rows = await _client
          .from(SupaTables.goodsReceipts)
          .select(
            '$_receiptColumns, goods_receipt_items(id, receipt_id, '
            'invoice_item_id, product_id, quantity_received, unit_cost, '
            'products(name))',
          )
          .eq('invoice_id', invoiceId)
          .order('received_at', ascending: false);

      return (rows as List)
          .map((json) => GoodsReceipt.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching goods receipts',
        tag: 'PurchasingRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Posting penerimaan (boleh parsial) — atomik, idempoten, mencatat ledger.
  ///
  /// `idempotencyKey` dibentuk pemanggil dan dipakai ulang saat retry supaya
  /// double-tap tidak membuat dua penerimaan.
  Future<Map<String, dynamic>> postReceipt({
    required String invoiceId,
    required List<ReceiveLine> lines,
    String? idempotencyKey,
    String? notes,
  }) async {
    final items = lines
        .where((line) => line.quantity > 0)
        .map(
          (line) => {
            'invoice_item_id': line.item.id,
            'quantity_received': line.quantity,
          },
        )
        .toList();

    final response = await _client.rpc(
      'post_goods_receipt',
      params: {
        'p_invoice_id': invoiceId,
        'p_items': items,
        'p_idempotency_key': idempotencyKey ?? Idempotency.newKey('receipt'),
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<void> reverseReceipt(String receiptId, String reason) async {
    await _client.rpc(
      'reverse_goods_receipt',
      params: {'p_receipt_id': receiptId, 'p_reason': reason},
    );
  }

  /// Kunci izin yang dipakai layar pembelian.
  static const String managePermission = Perm.purchasingManage;
  static const String receivePermission = Perm.purchasingReceive;

  String _dateParam(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
