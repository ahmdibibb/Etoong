import 'dart:ui' show FlutterView;

import 'package:flutter/services.dart';
import '../config/app_theme.dart';

/// Aturan orientasi aplikasi.
///
/// Ponsel hanya portrait; tablet hanya landscape, tanpa pengecualian layar.
class OrientationPolicy {
  const OrientationPolicy._();

  /// Orientasi yang diizinkan untuk layar dengan sisi terpendek [shortestSide].
  static List<DeviceOrientation> orientationsForSide(double shortestSide) {
    if (shortestSide >= AppTheme.kTabletBreakpoint) {
      return const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ];
    }
    return const [DeviceOrientation.portraitUp];
  }

  /// [DeviceOrientation] pertama yang dipakai saat aplikasi dibuka.
  ///
  /// `setPreferredOrientations` hanya menyatakan daftar yang boleh dan bisa
  /// dipakai; urutan pertama yang menentukan default saat aplikasi dibuka.
  static DeviceOrientation defaultForSide(double shortestSide) =>
      orientationsForSide(shortestSide).first;

  /// Membaca sisi terpendek layar perangkat sebelum ada widget di layar.
  static double deviceShortestSide(FlutterView view) =>
      view.physicalSize.shortestSide / view.devicePixelRatio;

  /// Menerapkan aturan orientasi tetap ke sistem saat aplikasi dimulai.
  static Future<void> apply(FlutterView view) {
    final side = deviceShortestSide(view);
    return SystemChrome.setPreferredOrientations(orientationsForSide(side));
  }
}
