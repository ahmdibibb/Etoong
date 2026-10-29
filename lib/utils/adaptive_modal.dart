import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'responsive.dart';

/// Membuka modal bottom sheet yang adaptif terhadap ukuran layar:
/// - Pada smartphone: tampil sebagai bottom sheet standar (full-width).
/// - Pada tablet / layar lebar: lebarnya dibatasi secara proporsional ([maxWidth],
///   default 540dp) dan otomatis berada di tengah bawah layar (standar Material 3
///   Large Screen Sheet), sehingga tidak melar berlebihan dan ergonomis bagi kasir.
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  Color backgroundColor = Colors.transparent,
  double maxWidth = AppTheme.kMaxModalWidth,
  bool useRootNavigator = false,
  bool enableDrag = true,
  bool isDismissible = true,
  Color? barrierColor,
  ShapeBorder? shape,
  Clip clipBehavior = Clip.none,
}) {
  final isTablet = context.isTablet;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    enableDrag: enableDrag,
    isDismissible: isDismissible,
    barrierColor: barrierColor,
    backgroundColor: backgroundColor,
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: BoxConstraints(
      maxWidth: isTablet ? maxWidth : double.infinity,
    ),
    builder: (sheetContext) {
      if (!isTablet) {
        return builder(sheetContext);
      }
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: builder(sheetContext),
        ),
      );
    },
  );
}
