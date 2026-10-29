import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// Breakpoint standar untuk adaptasi layout layar.
///
/// Semua ambang diukur pada `shortestSide`, bukan lebar viewport, supaya
/// keputusan "ini tablet" tidak berubah saat perangkat diputar.
class ResponsiveBreakpoints {
  const ResponsiveBreakpoints._();

  /// Batas minimum tablet. Di bawah ini dianggap ponsel.
  static const double tablet = AppTheme.kTabletBreakpoint;

  /// Batas tablet besar / landscape lebar.
  static const double largeTablet = AppTheme.kLargeTabletBreakpoint;

  /// Batas desktop monitor.
  static const double desktop = AppTheme.kDesktopBreakpoint;
}

/// Extension pada [BuildContext] untuk pengecekan ukuran layar secara reaktif.
///
/// Dipakai `MediaQuery` sehingga widget ikut dibangun ulang saat ukuran
/// berubah (rotasi, mode multi-window, keyboard muncul).
extension ResponsiveContext on BuildContext {
  /// Lebar layar saat ini dalam logical pixel.
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// Tinggi layar saat ini dalam logical pixel.
  double get screenHeight => MediaQuery.sizeOf(this).height;

  /// Sisi terpendek layar dalam logical pixel.
  double get screenShortestSide => MediaQuery.sizeOf(this).shortestSide;

  /// `true` jika perangkat adalah tablet (`shortestSide >= 600dp`).
  ///
  /// Stabil di portrait maupun landscape: tablet portrait 800x1280 tetap
  /// tablet, ponsel landscape 844x390 tetap ponsel.
  bool get isTablet => screenShortestSide >= ResponsiveBreakpoints.tablet;

  /// `true` jika tablet dengan ruang mendatar lega (`shortestSide >= 900dp`).
  bool get isLargeTablet =>
      screenShortestSide >= ResponsiveBreakpoints.largeTablet;

  /// `true` jika tablet dan sedang landscape.
  bool get isTabletLandscape => isTablet && isLandscape;

  /// `true` jika tablet dan sedang portrait.
  bool get isTabletPortrait => isTablet && !isLandscape;

  /// `true` jika layar desktop / monitor.
  bool get isDesktop => screenShortestSide >= ResponsiveBreakpoints.desktop;

  /// `true` jika orientasi layar saat ini adalah landscape.
  bool get isLandscape =>
      MediaQuery.orientationOf(this) == Orientation.landscape;
}
