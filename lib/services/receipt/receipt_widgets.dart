import 'package:flutter/material.dart';

/// Reusable receipt row widget — displays a label-value pair in a receipt layout.
/// Used in the mockup receipt dialog preview.
class MockupReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final bool isMono;
  final Color? valueColor;
  final double fontSize;

  const MockupReceiptRow(
    this.label,
    this.value, {
    super.key,
    this.isBold = false,
    this.isMono = false,
    this.valueColor,
    this.fontSize = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              color: const Color(0xFF556066),
              fontFamily: isMono ? 'monospace' : null,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
            color: valueColor ?? const Color(0xFF0E1D27),
            fontFamily: isMono ? 'monospace' : null,
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }
}

/// Custom dashed divider line — legacy support for receipt sections.
class CustomDashedDivider extends StatelessWidget {
  final Color? color;
  const CustomDashedDivider({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return ThermalDashedDivider(color: color ?? const Color(0xFFBEC8CE));
  }
}

/// Thermal dashed divider matching thermal printer ticket look.
class ThermalDashedDivider extends StatelessWidget {
  final Color color;
  final double verticalPadding;

  const ThermalDashedDivider({
    super.key,
    this.color = const Color(0xFFBEC8CE),
    this.verticalPadding = 8.0,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boxWidth = constraints.maxWidth;
          const dashWidth = 4.0;
          const dashSpace = 3.5;
          final count = (boxWidth / (dashWidth + dashSpace)).floor();
          if (count <= 0) return const SizedBox.shrink();
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(count, (_) {
              return SizedBox(
                width: dashWidth,
                height: 1.2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.6),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

/// Serrated edge for thermal paper mockup (sawtooth triangles).
class SawtoothEdge extends StatelessWidget {
  final double height;
  final Color color;
  final bool isTop;

  const SawtoothEdge({
    super.key,
    this.height = 10.0,
    this.color = Colors.white,
    this.isTop = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SawtoothPainter(color: color, isTop: isTop),
      ),
    );
  }
}

class _SawtoothPainter extends CustomPainter {
  final Color color;
  final bool isTop;

  _SawtoothPainter({required this.color, required this.isTop});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path();
    const double toothWidth = 8.5;
    final int count = (size.width / toothWidth).ceil();
    final double step = size.width / (count > 0 ? count : 1);

    if (isTop) {
      path.moveTo(0, size.height);
      for (int i = 0; i < count; i++) {
        final double x0 = i * step;
        final double xMid = x0 + step / 2;
        final double x1 = (i + 1) * step;
        path.lineTo(xMid, 0);
        path.lineTo(x1, size.height);
      }
      path.lineTo(size.width, size.height);
      path.close();
    } else {
      path.moveTo(0, 0);
      for (int i = 0; i < count; i++) {
        final double x0 = i * step;
        final double xMid = x0 + step / 2;
        final double x1 = (i + 1) * step;
        path.lineTo(xMid, size.height);
        path.lineTo(x1, 0);
      }
      path.lineTo(size.width, 0);
      path.close();
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SawtoothPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isTop != isTop;
}

/// Simulated Vector QR Code matching Stitch design.
class ReceiptQrSimulator extends StatelessWidget {
  final String receiptCode;
  final double size;

  const ReceiptQrSimulator({
    super.key,
    required this.receiptCode,
    this.size = 76.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFBEC8CE).withValues(alpha: 0.4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: const CustomPaint(painter: _QrSimulatorPainter()),
          ),
          const SizedBox(height: 4),
          Text(
            receiptCode,
            style: const TextStyle(
              fontSize: 9,
              fontFamily: 'monospace',
              color: Color(0xFF8A94A6),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _QrSimulatorPainter extends CustomPainter {
  const _QrSimulatorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0E1D27)
      ..style = PaintingStyle.fill;
    final clearPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final cellSize = size.width / 25.0;

    void drawCell(int x, int y, [int w = 1, int h = 1]) {
      canvas.drawRect(
        Rect.fromLTWH(x * cellSize, y * cellSize, w * cellSize, h * cellSize),
        paint,
      );
    }

    void drawFinder(int startX, int startY) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            startX * cellSize,
            startY * cellSize,
            7 * cellSize,
            7 * cellSize,
          ),
          Radius.circular(cellSize * 0.8),
        ),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          (startX + 1) * cellSize,
          (startY + 1) * cellSize,
          5 * cellSize,
          5 * cellSize,
        ),
        clearPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          (startX + 2) * cellSize,
          (startY + 2) * cellSize,
          3 * cellSize,
          3 * cellSize,
        ),
        paint,
      );
    }

    // Three Finder patterns
    drawFinder(1, 1);
    drawFinder(17, 1);
    drawFinder(1, 17);

    // Simulated data grid points matching Stitch thermal receipt
    const points = [
      [9, 2, 2, 1],
      [12, 1, 1, 3],
      [14, 3, 2, 2],
      [9, 5, 2, 3],
      [12, 6, 3, 1],
      [2, 9, 2, 2],
      [5, 10, 1, 3],
      [7, 9, 2, 1],
      [10, 9, 2, 2],
      [13, 9, 3, 2],
      [17, 9, 1, 2],
      [19, 10, 3, 1],
      [23, 9, 1, 3],
      [9, 12, 1, 3],
      [11, 12, 2, 2],
      [14, 13, 2, 2],
      [17, 13, 1, 3],
      [20, 12, 2, 2],
      [9, 16, 3, 1],
      [13, 16, 2, 3],
      [16, 17, 2, 1],
      [19, 16, 1, 2],
      [22, 16, 2, 2],
      [9, 18, 2, 3],
      [12, 20, 1, 2],
      [15, 21, 3, 2],
      [19, 19, 2, 2],
      [22, 20, 2, 3],
    ];

    for (final p in points) {
      drawCell(p[0], p[1], p[2], p[3]);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
