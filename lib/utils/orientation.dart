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

  /// Membaca sisi terpendek layar fisik perangkat (`display`), bukan viewport.
  ///
  /// Mengembalikan `0` bila ukuran atau rasio piksel belum tersedia atau tidak
  /// valid, sehingga pemanggil tidak mengunci orientasi dari data kosong.
  static double deviceShortestSide(FlutterView view) {
    final display = view.display;
    final dpr = display.devicePixelRatio;
    final shortest = display.size.shortestSide;
    if (!dpr.isFinite || dpr <= 0 || !shortest.isFinite || shortest <= 0) {
      return 0;
    }
    return shortest / dpr;
  }

  /// Menerapkan aturan orientasi tetap ke sistem saat ukuran layar valid.
  static Future<void> apply(FlutterView view) {
    final side = deviceShortestSide(view);
    if (!side.isFinite || side <= 0) return Future<void>.value();
    return SystemChrome.setPreferredOrientations(orientationsForSide(side));
  }
}
