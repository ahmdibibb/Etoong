class DailyExpense {
  final String id;
  final DateTime expenseDate;
  final String categoryId;
  final String? categoryName;
  final String? categoryIcon;
  final int amount;
  final String? description;
  final DateTime createdAt;

  /// `drawer` (uang laci) atau `non_drawer` (di luar laci).
  final String fundSource;

  /// Keterangan bebas sumber dana, misalnya transfer BCA atau uang pemilik.
  final String? fundSourceNote;

  /// Shift terbuka tempat pengeluaran dicatat.
  final String? shiftId;

  const DailyExpense({
    required this.id,
    required this.expenseDate,
    required this.categoryId,
    this.categoryName,
    this.categoryIcon,
    required this.amount,
    this.description,
    required this.createdAt,
    this.fundSource = 'non_drawer',
    this.fundSourceNote,
    this.shiftId,
  });

  factory DailyExpense.fromJson(Map<String, dynamic> json) {
    // Handle joined category data
    final categoryData = json['expense_categories'] as Map<String, dynamic>?;

    return DailyExpense(
      id: json['id'] as String,
      expenseDate: DateTime.parse(json['expense_date'] as String).toLocal(),
      categoryId: json['category_id'] as String,
      categoryName: categoryData?['name'] as String?,
      categoryIcon: categoryData?['icon'] as String?,
      amount: (json['amount'] as num).toInt(),
      description: json['description'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      fundSource: json['fund_source'] as String? ?? 'non_drawer',
      fundSourceNote: json['fund_source_note'] as String?,
      shiftId: json['shift_id'] as String?,
    );
  }

  bool get isDrawerFund => fundSource == 'drawer';

  String get fundSourceLabel => isDrawerFund ? 'Uang laci' : 'Di luar laci';

  Map<String, dynamic> toJson() => {
    'expense_date': expenseDate.toUtc().toIso8601String(),
    'category_id': categoryId,
    'amount': amount,
    'description': description,
    'fund_source': fundSource,
    'fund_source_note': fundSourceNote,
    'shift_id': shiftId,
  };

  DailyExpense copyWith({
    String? id,
    DateTime? expenseDate,
    String? categoryId,
    String? categoryName,
    String? categoryIcon,
    int? amount,
    String? description,
    DateTime? createdAt,
    String? fundSource,
    String? fundSourceNote,
    String? shiftId,
  }) {
    return DailyExpense(
      id: id ?? this.id,
      expenseDate: expenseDate ?? this.expenseDate,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      categoryIcon: categoryIcon ?? this.categoryIcon,
      amount: amount ?? this.amount,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      fundSource: fundSource ?? this.fundSource,
      fundSourceNote: fundSourceNote ?? this.fundSourceNote,
      shiftId: shiftId ?? this.shiftId,
    );
  }
}
