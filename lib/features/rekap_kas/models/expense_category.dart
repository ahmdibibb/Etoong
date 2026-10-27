class ExpenseCategory {
  final String id;
  final String name;
  final String? icon;
  final bool isDefault;

  /// expense_categories.store_id — setiap kategori milik satu toko.
  final String? storeId;

  const ExpenseCategory({
    required this.id,
    required this.name,
    this.icon,
    required this.isDefault,
    this.storeId,
  });

  factory ExpenseCategory.fromJson(Map<String, dynamic> json) {
    return ExpenseCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      icon: json['icon'] as String?,
      isDefault: json['is_default'] as bool? ?? false,
      storeId: json['store_id'] as String?,
    );
  }

  /// Untuk INSERT ke Supabase.
  /// `store_id` TIDAK dikirim — trigger DB `set_expense_category_store_id`
  /// mengisinya dari `current_store_id()`.
  Map<String, dynamic> toJson() => {
    'name': name,
    'icon': icon,
    'is_default': isDefault,
  };

  ExpenseCategory copyWith({
    String? id,
    String? name,
    String? icon,
    bool? isDefault,
    String? storeId,
  }) {
    return ExpenseCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      isDefault: isDefault ?? this.isDefault,
      storeId: storeId ?? this.storeId,
    );
  }
}
