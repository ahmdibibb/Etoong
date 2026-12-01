import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class DevicePairingLink extends StatelessWidget {
  const DevicePairingLink({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => context.push('/device-pair'),
    style: TextButton.styleFrom(
      foregroundColor: color,
      minimumSize: const Size(48, 48),
    ),
    child: Text(
      'Punya kode pasang?',
      textAlign: TextAlign.center,
      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500),
    ),
  );
}
