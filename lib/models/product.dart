class Product {
  final String id;
  final String name;
  final String category;
  final int price;
  final String? description;
  final String? createdBy;
  final int currentStock;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.description,
    this.createdBy,
    this.currentStock = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String,
      name: json['name'] as String,
      category: json['category'] as String,
      price: json['price'] as int,
      description: json['description'] as String?,
      createdBy: json['created_by'] as String?,
      currentStock: (json['current_stock'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  /// For Supabase inserts (excludes auto-generated fields)
  Map<String, dynamic> toJson() => {
    'name': name,
    'category': category,
    'price': price,
    'description': description,
    'created_by': createdBy,
  };

  /// For local persistence (includes all fields)
  Map<String, dynamic> toFullJson() => {
    'id': id,
    'name': name,
    'category': category,
    'price': price,
    'description': description,
    'created_by': createdBy,
    'current_stock': currentStock,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Product copyWith({
    String? id,
    String? name,
    String? category,
    int? price,
    String? description,
    String? createdBy,
    int? currentStock,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      description: description ?? this.description,
      createdBy: createdBy ?? this.createdBy,
      currentStock: currentStock ?? this.currentStock,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

