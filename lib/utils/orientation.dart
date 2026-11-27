import 'dart:ui' show FlutterView;

import 'package:flutter/services.dart';
import '../config/app_theme.dart';

/// Aturan orientasi aplikasi.
///
/// Ponsel memakai portrait, dengan pilihan landscape pada layar masuk dan
/// kunci PIN. Tablet selalu bisa dipakai tegak atau mendatar.
class OrientationPolicy {
  const OrientationPolicy._();

  /// Orientasi yang diizinkan untuk layar dengan sisi terpendek [shortestSide].
  static List<DeviceOrientation> orientationsForSide(double shortestSide) {
    if (shortestSide >= AppTheme.kTabletBreakpoint) {
      return const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
        DeviceOrientation.portraitUp,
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

  /// Menerapkan aturan orientasi ke sistem.
  static Future<void> apply(FlutterView view, {bool pinEntry = false}) {
    final side = deviceShortestSide(view);
    final orientations = orientationsForSide(side);
    return SystemChrome.setPreferredOrientations(
      pinEntry && side < AppTheme.kTabletBreakpoint
          ? const [
              DeviceOrientation.portraitUp,
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : orientations,
    );
  }
}
