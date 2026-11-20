import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/region.dart';

const regionAssetPath = 'assets/data/wilayah.json';

/// Aset wilayah ikut bundel aplikasi, jadi dibaca sekali lalu disimpan di
/// memori selama sesi.
final regionCatalogProvider = FutureProvider<RegionCatalog>((ref) async {
  final raw = await rootBundle.loadString(regionAssetPath);
  return RegionCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});
