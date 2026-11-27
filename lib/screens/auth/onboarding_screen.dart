import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../utils/responsive.dart';

/// Onboarding / Welcome screen that adapts to Phone and Tablet layouts
/// based on the Figma design (node 11:8 for Phone, node 11:42 for Tablet).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // If tablet or wide screen (width >= 680), use the Tablet layout.
    // Otherwise use the Phone layout.
    final useTabletLayout = context.isTablet || context.screenWidth >= 680;

    return Scaffold(
      body: useTabletLayout
          ? const _TabletOnboardingView()
          : const _PhoneOnboardingView(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PHONE ONBOARDING VIEW (Figma node 11:8)
// ─────────────────────────────────────────────────────────────────────────────
class _PhoneOnboardingView extends StatelessWidget {
  const _PhoneOnboardingView();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.35, -0.85),
          radius: 1.35,
          colors: [
            Color(0xFF4733BA),
            Color(0xFF33306C),
            Color(0xFF253043),
            Color(0xFF242E3F),
          ],
          stops: [0.0, 0.33, 0.67, 1.0],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 32,
                  maxWidth: 420,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 8),

                    // Illustration with soft radial blend
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (size.width * 0.65).clamp(180, 240),
                          maxHeight: (size.height * 0.34).clamp(180, 240),
                        ),
                        child: Image.asset(
                          'assets/images/onboarding_phone_illustration.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Titles & Indicator Section
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Kelola Bisnis\nLebih Cerdas',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 27,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            letterSpacing: -0.3,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'Aplikasi wirausaha & kasir lengkap untuk kelola bisnis lebih cerdas bersama Etoong.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              height: 1.4,
                              color: const Color(0xFFACAFBA),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Carousel Dots Indicator (3 dots, first active)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 18,
                              height: 6,
                              decoration: BoxDecoration(
                                color: const Color(0xFF5143D8),
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: const Color(0xFF8A8D98),
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: const Color(0xFF8A8D98),
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Action Buttons (Daftar Akun & Masuk)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: () => context.push('/register'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF4D3CDD),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              'Daftar Akun',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: () => context.push('/login'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(
                                color: Colors.white,
                                width: 1,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              'Masuk',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const _PairingLink(color: Colors.white),
                      ],
                    ),

                    const SizedBox(height: 8),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TABLET ONBOARDING VIEW (Figma node 11:42)
// ─────────────────────────────────────────────────────────────────────────────
class _TabletOnboardingView extends StatelessWidget {
  const _TabletOnboardingView();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ─── Left Section (Dark slate blue #252F41) ───
        Expanded(
          flex: 58,
          child: Container(
            color: const Color(0xFF252F41),
            child: SafeArea(
              right: false,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 48,
                    vertical: 36,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 72).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Business analytics illustration
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: 340,
                              maxHeight: 280,
                            ),
                            child: Image.asset(
                              'assets/images/onboarding_tablet_illustration.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),

                        const SizedBox(height: 36),

                        // Heading
                        Text(
                          'Teknologi Kami\nMenganalisa Perilaku\nKonsumen Lebih Pasti',
                          style: GoogleFonts.inter(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            letterSpacing: -0.4,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),

        // ─── Right Section (White Card #FFFFFF) ───
        Expanded(
          flex: 42,
          child: Container(
            color: Colors.white,
            child: SafeArea(
              left: false,
              child: Stack(
                children: [
                  // Top-left decorative dots pattern
                  Positioned(
                    top: 24,
                    left: 24,
                    child: Image.asset(
                      'assets/images/onboarding_tablet_decor.png',
                      width: 64,
                      height: 39,
                      fit: BoxFit.contain,
                    ),
                  ),

                  // Bottom-right decorative dots pattern
                  Positioned(
                    bottom: 24,
                    right: 24,
                    child: Image.asset(
                      'assets/images/onboarding_tablet_decor.png',
                      width: 64,
                      height: 39,
                      fit: BoxFit.contain,
                    ),
                  ),

                  // Center Content (Logo, Subtitle, Buttons)
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 36,
                        vertical: 32,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Brand Logo: Etoong
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 68,
                                  height: 68,
                                  decoration: const BoxDecoration(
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
                                    child: Image.asset(
                                      'assets/images/icon.png',
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Etoong',
                                  style: GoogleFonts.inter(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: const Color(0xFF1A2B48),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // Subtitle
                            Text(
                              'Aplikasi Wirausaha Lengkap,\nKelola Bisnis Lebih Cerdas',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                height: 1.35,
                                color: const Color(0xFF242E40),
                              ),
                            ),

                            const SizedBox(height: 36),

                            // Primary Button: "Daftar"
                            SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: () => context.push('/register'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF4D3CDD),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                ),
                                child: Text(
                                  'Daftar',
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 12),

                            // Outlined Button: "Masuk"
                            SizedBox(
                              height: 48,
                              child: OutlinedButton(
                                onPressed: () => context.push('/login'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF263047),
                                  side: const BorderSide(
                                    color: Color(0xFF3C4285),
                                    width: 1,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                ),
                                child: Text(
                                  'Masuk',
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const _PairingLink(color: Color(0xFF263047)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PairingLink extends StatelessWidget {
  const _PairingLink({required this.color});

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
