import 'package:flutter/material.dart';

/// Menggulir isian ke atas papan tuts ketika salah satu keturunannya mendapat
/// fokus, bukan hanya menambah ruang di dasar halaman.
class RevealOnFocus extends StatefulWidget {
  const RevealOnFocus({super.key, required this.child});

  final Widget child;

  @override
  State<RevealOnFocus> createState() => _RevealOnFocusState();
}

class _RevealOnFocusState extends State<RevealOnFocus> {
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = this.context;
      if (!context.mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.15,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (hasFocus) {
      if (hasFocus) _reveal();
    },
    child: widget.child,
  );
}
