import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../providers/auth_provider.dart';
import '../../utils/indonesian_phone.dart';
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
  static const _hintColor = Color(0xFF475569);

  final _emailController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _agreeTerms = false;

  @override
  void dispose() {
    _emailController.dispose();
    _whatsappController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (ref.read(authNotifierProvider).isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    if (!_agreeTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Centang persetujuan syarat dan kebijakan untuk mendaftar.',
          ),
        ),
      );
      return;
    }

    final authNotifier = ref.read(authNotifierProvider.notifier);
    final errorMessage = await authNotifier.signUp(
      email: _emailController.text.trim(),
      password: _passwordController.text,
      whatsapp: _whatsappController.text,
    );

    if (!mounted) return;
    if (errorMessage == null) {
      final email = Uri.encodeQueryComponent(_emailController.text.trim());
      context.go('/verify-email?email=$email');
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage)));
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
          if (!isTablet) ...[
            const Center(child: AuthLogo(size: 58, fontSize: 24)),
            const SizedBox(height: 16),
          ],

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

          Wrap(
            alignment: isTablet ? WrapAlignment.start : WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Sudah memiliki akun? ',
                style: GoogleFonts.inter(
                  color: const Color(0xFF64748B),
                  fontSize: 13,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => context.pushReplacement('/login'),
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

          AuthTextField(
            controller: _emailController,
            label: 'Email',
            hint: 'Contoh: etoongemail@gmail.com',
            hintColor: _hintColor,
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty) return 'Email wajib diisi';
              final email = val.trim();
              final valid = RegExp(
                r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
              ).hasMatch(email);
              if (!valid) return 'Masukkan format email yang valid';
              return null;
            },
          ),

          AuthTextField(
            controller: _whatsappController,
            label: 'Nomor WhatsApp',
            hint: 'Contoh: 081234567890',
            hintColor: _hintColor,
            prefixIcon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            errorMaxLines: 4,
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Nomor WhatsApp wajib diisi.';
              }
              if (!isIndonesianPhone(stripPhoneSeparators(value))) {
                return 'Masukkan 10–15 digit, diawali 08, 62, atau +62.';
              }
              return null;
            },
          ),

          AuthTextField(
            controller: _passwordController,
            label: 'Kata Sandi',
            hint: 'Minimal 8 karakter',
            hintColor: _hintColor,
            prefixIcon: Icons.lock_outline,
            obscureText: _obscurePassword,
            suffix: _passwordVisibility(
              _obscurePassword,
              'kata sandi',
              () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Kata sandi wajib diisi';
              }
              if (val.length < 8) {
                return 'Kata sandi minimal 8 karakter';
              }
              return null;
            },
          ),

          AuthTextField(
            controller: _confirmController,
            label: 'Konfirmasi Kata Sandi',
            hint: 'Ulangi kata sandi Anda',
            hintColor: _hintColor,
            prefixIcon: Icons.lock_clock_outlined,
            obscureText: _obscureConfirm,
            suffix: _passwordVisibility(
              _obscureConfirm,
              'konfirmasi kata sandi',
              () => setState(() => _obscureConfirm = !_obscureConfirm),
            ),
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Konfirmasi kata sandi wajib diisi';
              }
              if (val != _passwordController.text) {
                return 'Konfirmasi kata sandi tidak sama';
              }
              return null;
            },
          ),

          const SizedBox(height: 4),

          CheckboxListTile(
            value: _agreeTerms,
            onChanged: (value) => setState(() => _agreeTerms = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.standard,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            activeColor: const Color(0xFF4D3CDD),
            title: Text(
              'Dengan ini saya menyatakan telah membaca & menyetujui Ketentuan Layanan dan Kebijakan Privasi Etoong.',
              style: GoogleFonts.inter(
                color: const Color(0xFF475569),
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),

          const SizedBox(height: 20),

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
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(
                tooltip: 'Kembali',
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
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: isTablet ? 36 : 20,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isTablet ? 900 : 420),
                    child: isTablet
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ─── Left Side: Benefit / Features Showcase ───
                              Expanded(
                                flex: 5,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    right: 40,
                                    top: 16,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _passwordVisibility(bool obscure, String field, VoidCallback toggle) {
    return IconButton(
      tooltip: obscure ? 'Tampilkan $field' : 'Sembunyikan $field',
      icon: Icon(
        obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
      onPressed: toggle,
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
