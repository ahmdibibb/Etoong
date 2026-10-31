import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AuthLogo extends StatelessWidget {
  final double size;
  final bool showText;
  final double fontSize;

  const AuthLogo({
    super.key,
    this.size = 64,
    this.showText = true,
    this.fontSize = 26,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(
            child: Image.asset('assets/images/icon.png', fit: BoxFit.cover),
          ),
        ),
        if (showText) ...[
          const SizedBox(height: 10),
          Text(
            'Etoong',
            style: GoogleFonts.inter(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1A2B48),
              letterSpacing: -0.5,
            ),
          ),
        ],
      ],
    );
  }
}
