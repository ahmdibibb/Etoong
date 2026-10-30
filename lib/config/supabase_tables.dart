/// Supabase table and column name constants.
/// Prevents typos in query strings and centralises schema references.
library;

class SupaTables {
  SupaTables._();

  static const String profiles = 'profiles';
  static const String products = 'products';
  static const String transactions = 'transactions';
  static const String transactionItems = 'transaction_items';
  static const String expenseCategories = 'expense_categories';
  static const String dailyExpenses = 'daily_expenses';
  static const String stores = 'stores';
  static const String employees = 'employees';
  static const String attendanceRecords = 'attendance_records';
  static const String stockOpnameSessions = 'stock_opname_sessions';
  static const String stockOpnameItems = 'stock_opname_items';
}

class SupaCols {
  SupaCols._();

  // ── Shared ──
  static const String id = 'id';
  static const String createdAt = 'created_at';

  // ── Profiles ──
  static const String fullName = 'full_name';
  static const String email = 'email';

  // ── Products ──
  static const String name = 'name';
  static const String category = 'category';
  static const String price = 'price';
  static const String description = 'description';
  static const String createdBy = 'created_by';
  static const String updatedAt = 'updated_at';

  // ── Transactions ──
  static const String invoiceNumber = 'invoice_number';
  static const String totalAmount = 'total_amount';
  static const String paymentMethod = 'payment_method';
  static const String cashierId = 'cashier_id';
  static const String taxAmount = 'tax_amount';
  static const String storeId = 'store_id';

  // ── Transaction Items ──
  static const String transactionId = 'transaction_id';
  static const String productId = 'product_id';
  static const String productName = 'product_name';
  static const String productPrice = 'product_price';
  static const String quantity = 'quantity';
  static const String subtotal = 'subtotal';

  // ── Daily expenses ──
  static const String expenseDate = 'expense_date';
  static const String categoryId = 'category_id';
  static const String amount = 'amount';
}
