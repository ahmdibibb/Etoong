import 'package:flutter/material.dart';

/// Ikon per kelompok, bukan per 21 kode, memakai ikon Material yang sudah
/// dipakai repo.
IconData businessGroupIcon(String? groupCode) => switch (groupCode) {
  'food_beverage' => Icons.restaurant_outlined,
  'retail' => Icons.storefront_outlined,
  'service' => Icons.design_services_outlined,
  _ => Icons.business_outlined,
};
