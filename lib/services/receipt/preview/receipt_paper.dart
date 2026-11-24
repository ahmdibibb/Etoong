import 'package:flutter/material.dart';

import '../receipt_widgets.dart';

/// Kertas thermal struk: bingkai putih dengan tepi bergerigi di atas dan bawah.
///
/// Isi kertas dioper sebagai [child] supaya widget ini tidak perlu tahu jenis
/// struknya. Dipindah apa adanya dari blok "Thermal Paper Container" di
/// `ReceiptPreviewDialog`.
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140F172A),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Top Serrated Sawtooth Edge
          const SawtoothEdge(color: Colors.white, isTop: true, height: 10),

          // Paper Content
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: child,
          ),

          // Bottom Serrated Sawtooth Edge
          const SawtoothEdge(color: Colors.white, isTop: false, height: 10),
        ],
      ),
    );
  }
}
