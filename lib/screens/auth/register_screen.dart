import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../providers/auth_provider.dart';
import '../../utils/responsive.dart';
import 'widgets/auth_logo.dart';
import 'widgets/auth_text_field.dart';
import 'widgets/auth_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _referralController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _agreeTerms = true;
  bool _showReferralField = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_agreeTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anda harus menyetujui Ketentuan Layanan & Kebijakan Privasi.'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    if (_passwordController.text != _confirmController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kata sandi dan Konfirmasi Kata Sandi tidak cocok.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final authNotifier = ref.read(authNotifierProvider.notifier);
    final errorMessage = await authNotifier.signUp(
      _emailController.text.trim(),
      _passwordController.text,
      _nameController.text.trim(),
    );

    if (errorMessage == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Registrasi berhasil! Silakan periksa email Anda untuk verifikasi akun.',
          ),
          backgroundColor: Colors.green,
        ),
      );
      context.pushReplacement('/login');
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Registrasi gagal: $errorMessage'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState.isLoading;
    final isTablet = context.isTablet || context.screenWidth >= 760;

    final formWidget = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // On mobile, show logo at top of form
          if (!isTablet) ...[
            const Center(
              child: AuthLogo(size: 58, fontSize: 24),
            ),
            const SizedBox(height: 16),
          ],

          // Title: "Daftar Akun"
          Text(
            'Daftar Akun',
            textAlign: isTablet ? TextAlign.left : TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),

          // Switch to Login
          Row(
            mainAxisAlignment:
                isTablet ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              Text(
                'Sudah memiliki akun? ',
                style: GoogleFonts.inter(
                  color: const Color(0xFF64748B),
                  fontSize: 13,
                ),
              ),
              GestureDetector(
                onTap: () => context.pushReplacement('/login'),
                child: Text(
                  'Masuk',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Nama Lengkap / Usaha
          AuthTextField(
            controller: _nameController,
            label: 'Nama Lengkap / Usaha',
            hint: 'Contoh: Budi Santoso (Toko Berkah)',
            prefixIcon: Icons.storefront_outlined,
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Nama lengkap atau nama usaha wajib diisi';
              }
              return null;
            },
          ),

          // Email
          AuthTextField(
            controller: _emailController,
            label: 'Email',
            hint: 'Contoh: etoongemail@gmail.com',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty) return 'Email wajib diisi';
              if (!val.contains('@')) return 'Email tidak valid';
              return null;
            },
          ),

          // Kata Sandi
          AuthTextField(
            controller: _passwordController,
            label: 'Kata Sandi',
            hint: 'Minimal 8 karakter',
            prefixIcon: Icons.lock_outline,
            isPassword: true,
            obscureText: _obscurePassword,
            onToggleVisibility: () {
              setState(() => _obscurePassword = !_obscurePassword);
            },
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Kata sandi wajib diisi';
              }
              if (val.length < 6) {
                return 'Kata sandi minimal 6 karakter';
              }
              return null;
            },
          ),

          // Konfirmasi Kata Sandi
          AuthTextField(
            controller: _confirmController,
            label: 'Konfirmasi Kata Sandi',
            hint: 'Ulangi kata sandi Anda',
            prefixIcon: Icons.lock_clock_outlined,
            isPassword: true,
            obscureText: _obscureConfirm,
            onToggleVisibility: () {
              setState(() => _obscureConfirm = !_obscureConfirm);
            },
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Konfirmasi kata sandi wajib diisi';
              }
              return null;
            },
          ),

          // Referral Code Toggle
          Row(
            children: [
              Text(
                'Punya kode referral? ',
                style: GoogleFonts.inter(
                  color: const Color(0xFF64748B),
                  fontSize: 12,
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _showReferralField = !_showReferralField;
                  });
                },
                child: Text(
                  _showReferralField ? 'Tutup' : 'Gunakan Referral',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),

          if (_showReferralField) ...[
            const SizedBox(height: 8),
            AuthTextField(
              controller: _referralController,
              hint: 'Masukkan kode referral (opsional)',
              prefixIcon: Icons.card_giftcard_outlined,
            ),
          ],

          const SizedBox(height: 12),

          // Checkbox Terms & Conditions
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: Checkbox(
                  value: _agreeTerms,
                  onChanged: (val) => setState(() => _agreeTerms = val ?? false),
                  activeColor: const Color(0xFF4D3CDD),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dengan ini saya menyatakan telah membaca & menyetujui Ketentuan Layanan dan Kebijakan Privasi Etoong.',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF64748B),
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Button: "Daftar"
          AuthButton(
            label: 'Daftar',
            onPressed: _handleRegister,
            isLoading: isLoading,
          ),

          const SizedBox(height: 12),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: isTablet ? 36 : 20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isTablet ? 900 : 420,
                  ),
                  child: isTablet
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ─── Left Side: Benefit / Features Showcase ───
                            Expanded(
                              flex: 5,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 40, top: 16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const AuthLogo(size: 64, fontSize: 28),
                                    const SizedBox(height: 28),
                                    Text(
                                      'Satu aplikasi untuk\nsegala jenis usaha',
                                      style: GoogleFonts.inter(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        height: 1.2,
                                        color: const Color(0xFF1E293B),
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Kelola kasir POS, stok barang, absensi karyawan, dan rekap keuangan dalam satu platform cerdas.',
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        height: 1.5,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(height: 28),

                                    // Benefit Cards
                                    _buildBenefitCard(
                                      icon: Icons.flash_on_rounded,
                                      title: 'Transaksi Kilat & Cetak Struk',
                                      desc:
                                          'Dukungan printer thermal bluetooth dan kasir POS cepat tanpa hambatan.',
                                    ),
                                    const SizedBox(height: 14),
                                    _buildBenefitCard(
                                      icon: Icons.bar_chart_rounded,
                                      title: 'Laporan Laba Rugi Real-Time',
                                      desc:
                                          'Pantau grafik omset, produk terlaris, dan arus kas harian akurat.',
                                    ),
                                    const SizedBox(height: 14),
                                    _buildBenefitCard(
                                      icon: Icons.shield_outlined,
                                      title: 'Keamanan Data Cloud',
                                      desc:
                                          'Data transaksi tersimpan aman dan tersinkronisasi otomatis.',
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // ─── Right Side: Registration Card ───
                            Expanded(
                              flex: 6,
                              child: Container(
                                padding: const EdgeInsets.all(32),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x0A000000),
                                      blurRadius: 20,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: formWidget,
                              ),
                            ),
                          ],
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 24,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: formWidget,
                        ),
                ),
              ),
            ),

            // Top-left back button
            Positioned(
              top: 8,
              left: 12,
              child: IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new,
                  size: 20,
                  color: Color(0xFF1E293B),
                ),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/onboarding');
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBenefitCard({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: const Color(0xFF4D3CDD)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
