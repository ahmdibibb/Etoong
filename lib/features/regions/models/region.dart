class Regency {
  const Regency({required this.code, required this.name});

  final String code;
  final String name;

  factory Regency.fromJson(Map<String, dynamic> json) {
    return Regency(
      code: '${json['code']}',
      name: (json['name'] as String?) ?? '',
    );
  }
}

class Province {
  const Province({
    required this.code,
    required this.name,
    required this.regencies,
  });

  final String code;
  final String name;
  final List<Regency> regencies;

  factory Province.fromJson(Map<String, dynamic> json) {
    return Province(
      code: '${json['code']}',
      name: (json['name'] as String?) ?? '',
      regencies: [
        for (final item in (json['regencies'] as List? ?? const []))
          Regency.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
    );
  }
}

class RegionCatalog {
  const RegionCatalog({
    required this.source,
    required this.retrieved,
    required this.provinces,
  });

  final String source;
  final String retrieved;
  final List<Province> provinces;

  factory RegionCatalog.fromJson(Map<String, dynamic> json) {
    return RegionCatalog(
      source: (json['source'] as String?) ?? '',
      retrieved: (json['retrieved'] as String?) ?? '',
      provinces: [
        for (final item in (json['provinces'] as List? ?? const []))
          Province.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
    );
  }

  Province? byCode(String? code) {
    if (code == null) return null;
    for (final province in provinces) {
      if (province.code == code) return province;
    }
    return null;
  }

  List<Regency> regenciesOf(String? provinceCode) =>
      byCode(provinceCode)?.regencies ?? const [];
}
