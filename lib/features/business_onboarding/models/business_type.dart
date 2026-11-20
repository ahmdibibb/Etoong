/// Katalog jenis usaha dari RPC `list_business_types` dan default pengaturan
/// toko dari RPC `get_store_setup_defaults`.
library;

class BusinessGroup {
  const BusinessGroup({
    required this.code,
    required this.label,
    required this.sortOrder,
  });

  final String code;
  final String label;
  final int sortOrder;

  factory BusinessGroup.fromJson(Map<String, dynamic> json) {
    return BusinessGroup(
      code: json['code'] as String,
      label: (json['label'] as String?) ?? '',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}

class BusinessType {
  const BusinessType({
    required this.code,
    required this.label,
    required this.groupCode,
    required this.sortOrder,
  });

  final String code;
  final String label;
  final String groupCode;
  final int sortOrder;

  factory BusinessType.fromJson(Map<String, dynamic> json) {
    return BusinessType(
      code: json['code'] as String,
      label: (json['label'] as String?) ?? '',
      groupCode: (json['group_code'] as String?) ?? 'other',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}

class BusinessTemplate {
  const BusinessTemplate({
    required this.productCategories,
    required this.expenseCategories,
    required this.inventoryEnabled,
    required this.isServiceDefault,
  });

  static const empty = BusinessTemplate(
    productCategories: [],
    expenseCategories: [],
    inventoryEnabled: false,
    isServiceDefault: false,
  );

  final List<String> productCategories;
  final List<String> expenseCategories;
  final bool inventoryEnabled;
  final bool isServiceDefault;

  bool get hasCategories =>
      productCategories.isNotEmpty || expenseCategories.isNotEmpty;

  factory BusinessTemplate.fromJson(Map<String, dynamic> json) {
    return BusinessTemplate(
      productCategories: _stringList(json['product_categories']),
      expenseCategories: _stringList(json['expense_categories']),
      inventoryEnabled: json['inventory_enabled'] as bool? ?? false,
      isServiceDefault: json['is_service_default'] as bool? ?? false,
    );
  }
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [for (final item in value) '$item'];
}

/// Membuang huruf besar-kecil dan diakritik supaya pencarian "kafe" menemukan
/// "Kafe" dan "kopi" tidak terpengaruh aksen.
String foldForSearch(String value) {
  const accents = <String, String>{
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ā': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ō': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u',
    'ç': 'c', 'ñ': 'n', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss',
  };
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(accents[char] ?? char);
  }
  return buffer.toString().trim();
}

class BusinessTypesCatalog {
  const BusinessTypesCatalog({
    required this.groups,
    required this.types,
    required this.templates,
  });

  static const empty = BusinessTypesCatalog(
    groups: [],
    types: [],
    templates: {},
  );

  final List<BusinessGroup> groups;
  final List<BusinessType> types;
  final Map<String, BusinessTemplate> templates;

  factory BusinessTypesCatalog.fromJson(Map<String, dynamic> json) {
    final rawTemplates = json['templates'];
    return BusinessTypesCatalog(
      groups: [
        for (final item in (json['groups'] as List? ?? const []))
          BusinessGroup.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      types: [
        for (final item in (json['types'] as List? ?? const []))
          BusinessType.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      templates: rawTemplates is Map
          ? {
              for (final entry in rawTemplates.entries)
                '${entry.key}': BusinessTemplate.fromJson(
                  Map<String, dynamic>.from(entry.value as Map),
                ),
            }
          : const {},
    );
  }

  BusinessType? typeByCode(String? code) {
    if (code == null) return null;
    for (final type in types) {
      if (type.code == code) return type;
    }
    return null;
  }

  BusinessGroup? groupByCode(String? code) {
    if (code == null) return null;
    for (final group in groups) {
      if (group.code == code) return group;
    }
    return null;
  }

  String groupLabel(String? groupCode) =>
      groupByCode(groupCode)?.label ?? 'Lainnya';

  BusinessTemplate templateForGroup(String? groupCode) {
    if (groupCode == null) return BusinessTemplate.empty;
    return templates[groupCode] ?? BusinessTemplate.empty;
  }

  BusinessTemplate templateForType(String? typeCode) =>
      templateForGroup(typeByCode(typeCode)?.groupCode);

  /// Menyaring berdasarkan nama jenis dan nama kelompok, tanpa peduli
  /// huruf besar-kecil maupun aksen.
  List<BusinessType> search(String query) {
    final folded = foldForSearch(query);
    if (folded.isEmpty) return types;
    return [
      for (final type in types)
        if (foldForSearch(type.label).contains(folded) ||
            foldForSearch(groupLabel(type.groupCode)).contains(folded))
          type,
    ];
  }
}

class StoreSetupDefaults {
  const StoreSetupDefaults({
    required this.businessTypeCode,
    required this.businessGroup,
    required this.inventoryEnabled,
    required this.isServiceDefault,
  });

  final String? businessTypeCode;
  final String businessGroup;
  final bool inventoryEnabled;
  final bool isServiceDefault;

  factory StoreSetupDefaults.fromJson(Map<String, dynamic> json) {
    return StoreSetupDefaults(
      businessTypeCode: json['business_type_code'] as String?,
      businessGroup: (json['business_group'] as String?) ?? 'other',
      inventoryEnabled: json['inventory_enabled'] as bool? ?? false,
      isServiceDefault: json['is_service_default'] as bool? ?? false,
    );
  }
}
