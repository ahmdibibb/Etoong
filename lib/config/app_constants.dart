/// Centralized constants for the Kopras POS application.
/// All magic strings that appear in multiple places should live here.
library;

/// Product categories — must match DB constraint:
/// `CHECK (category IN ('Makanan', 'Minuman', 'Snack'))`
class AppCategories {
  AppCategories._();

  static const String makanan = 'Makanan';
  static const String minuman = 'Minuman';
  static const String snack = 'Snack';

  /// Ordered list used by category tabs and dropdown menus.
  static const List<String> all = [makanan, minuman, snack];
}

/// Payment method constants.
/// UI labels (Indonesian) vs DB values (English) mapping.
class PaymentMethods {
  PaymentMethods._();

  // ── UI labels (shown to user) ──
  static const String tunaiLabel = 'Tunai';
  static const String edcLabel = 'EDC';
  static const String transferLabel = 'Transfer';

  // ── DB values (stored in Supabase) ──
  // Must match: `CHECK (payment_method IN ('Cash', 'EDC', 'Transfer'))`
  static const String cashDb = 'Cash';
  static const String edcDb = 'EDC';
  static const String transferDb = 'Transfer';

  /// Convert UI label → DB value.
  static String toDbValue(String uiLabel) {
    return switch (uiLabel) {
      tunaiLabel => cashDb,
      edcLabel => edcDb,
      transferLabel => transferDb,
      _ => uiLabel,
    };
  }

  /// Convert DB value → UI label.
  static String toUiLabel(String dbValue) {
    return switch (dbValue) {
      cashDb => tunaiLabel,
      edcDb => edcLabel,
      transferDb => transferLabel,
      _ => dbValue,
    };
  }

  /// Check if a payment method is cash (handles both UI and DB values).
  static bool isCash(String method) =>
      method == tunaiLabel || method == cashDb;

  /// Check if a payment method is transfer (handles both UI and DB values).
  static bool isTransfer(String method) =>
      method == transferLabel || method == transferDb;

  /// Check if a payment method is EDC (handles both UI and DB values).
  static bool isEdc(String method) =>
      method == edcLabel || method == edcDb;
}
