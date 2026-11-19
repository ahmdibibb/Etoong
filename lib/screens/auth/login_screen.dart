import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../providers/auth_provider.dart';
import '../../features/devices/providers/device_providers.dart';
import '../../config/app_theme.dart';
import '../../utils/responsive.dart';
import 'widgets/auth_logo.dart';
import 'widgets/auth_text_field.dart';
import 'widgets/auth_button.dart';

/// Login Screen matching Figma designs:
/// - Node 11:248 for Phone
/// - Node 11:224 & 11:225 for Tablet (two-column row layout for inputs)
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _rememberMe = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final authNotifier = ref.read(authNotifierProvider.notifier);
    final success = await authNotifier.signIn(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (!success && mounted) {
      final error = ref.read(authNotifierProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_loginErrorMessage(error)),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  String _loginErrorMessage(Object? error) {
    final message = error?.toString().toLowerCase() ?? '';
    if (message.contains('email') &&
        (message.contains('confirm') || message.contains('verifikasi'))) {
      return 'Email belum diverifikasi. Buka tautan konfirmasi di email Anda.';
    }
    if (message.contains('invalid login') ||
        message.contains('invalid credential')) {
      return 'Email atau kata sandi salah.';
    }
    if (message.contains('socket') ||
        message.contains('network') ||
        message.contains('connection')) {
      return 'Tidak dapat terhubung. Periksa koneksi internet Anda.';
    }
    if (message.contains('expired') || message.contains('session')) {
      return 'Sesi telah berakhir. Silakan masuk kembali.';
    }
    return 'Login gagal. Coba lagi beberapa saat.';
  }

  Future<void> _showForgotPasswordDialog() async {
    final resetEmailController = TextEditingController();
    bool isResetLoading = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppTheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              'Lupa Kata Sandi?',
              style: GoogleFonts.inter(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Masukkan email Anda untuk menerima tautan pemulihan kata sandi.',
                  style: GoogleFonts.inter(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: resetEmailController,
                  decoration: InputDecoration(
                    hintText: 'Contoh: nama@email.com',
                    prefixIcon: const Icon(Icons.email_outlined, size: 20),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                  keyboardType: TextInputType.emailAddress,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: isResetLoading ? null : () => Navigator.pop(ctx),
                child: Text(
                  'Batal',
                  style: GoogleFonts.inter(color: AppTheme.textMuted),
                ),
              ),
              ElevatedButton(
                onPressed: isResetLoading
                    ? null
                    : () async {
                        final email = resetEmailController.text.trim();
                        if (email.isEmpty || !email.contains('@')) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Masukkan email yang valid'),
                            ),
                          );
                          return;
                        }

                        setDialogState(() => isResetLoading = true);

                        try {
                          await ref
                              .read(authServiceProvider)
                              .sendPasswordReset(email);
                          if (!context.mounted) return;
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Tautan reset kata sandi telah dikirim ke email Anda!',
                              ),
                              backgroundColor: AppTheme.success,
                            ),
                          );
                        } catch (e) {
                          setDialogState(() => isResetLoading = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Tautan belum dapat dikirim. Coba lagi.',
                              ),
                              backgroundColor: AppTheme.error,
                            ),
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4D3CDD),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: isResetLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Kirim Tautan'),
              ),
            ],
          );
        },
      ),
    );
    resetEmailController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState.isLoading;
    final isTablet = context.isTablet || context.screenWidth >= 680;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: isTablet ? 36 : 24,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isTablet ? 580 : 380),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isTablet ? 36 : 22,
                      vertical: isTablet ? 34 : 26,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0C000000),
                          blurRadius: 24,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        isTablet
                            ? _buildTabletForm(isLoading)
                            : _buildPhoneForm(isLoading),
                        if (ref.watch(deviceTokenProvider).value != null)
                          TextButton(
                            onPressed: () => context.go('/device-login'),
                            child: const Text('Masuk dengan nama'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Top-left back button to onboarding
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

  // ───────────────────────────────────────────────────────────────────────────
  // TABLET FORM (Figma node 11:224 & 11:225 - side-by-side Email & Password)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildTabletForm(bool isLoading) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Logo centered at top
          const Center(child: AuthLogo(size: 58, fontSize: 26)),
          const SizedBox(height: 24),

          // Header Row: "Masuk ke Akun" on left, "Belum memiliki akun? Daftar" on right
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                'Masuk ke Akun',
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1E293B),
                  letterSpacing: -0.3,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Belum memiliki akun? ',
                    style: GoogleFonts.inter(
                      color: const Color(0xFF64748B),
                      fontSize: 13,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => context.pushReplacement('/register'),
                    child: Text(
                      'Daftar',
                      style: GoogleFonts.inter(
                        color: const Color(0xFF4D3CDD),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Side-by-side inputs: [ Email ] and [ Kata Sandi ]
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AuthTextField(
                  controller: _emailController,
                  label: 'Email',
                  hint: 'Contoh: nama@email.com',
                  prefixIcon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Email wajib diisi';
                    }
                    if (!val.contains('@')) return 'Email tidak valid';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: AuthTextField(
                  controller: _passwordController,
                  label: 'Kata Sandi',
                  hint: '••••••••',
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
                    return null;
                  },
                ),
              ),
            ],
          ),

          // Row: "Ingat Saya" on left, "Lupa kata sandi?" on right
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _rememberMe,
                      onChanged: (val) =>
                          setState(() => _rememberMe = val ?? false),
                      activeColor: const Color(0xFF4D3CDD),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Ingat Saya',
                    style: GoogleFonts.inter(
                      color: const Color(0xFF475569),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: _showForgotPasswordDialog,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Lupa kata sandi?',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Action Button: "Masuk"
          AuthButton(
            label: 'Masuk',
            onPressed: _handleLogin,
            isLoading: isLoading,
          ),
          const SizedBox(height: 20),

          // Footer: "Butuh bantuan? Hubungi Support"
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Butuh bantuan? ',
                style: GoogleFonts.inter(
                  color: const Color(0xFF94A3B8),
                  fontSize: 12,
                ),
              ),
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Silakan hubungi support di support@etoong.id',
                      ),
                    ),
                  );
                },
                child: Text(
                  'Hubungi Support',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PHONE FORM (Figma node 11:248 - vertical column layout)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildPhoneForm(bool isLoading) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Logo centered
          const Center(child: AuthLogo(size: 58, fontSize: 24)),
          const SizedBox(height: 18),

          // Title: "Masuk ke Akun"
          Text(
            'Masuk ke Akun',
            textAlign: TextAlign.left,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),

          // Subtitle / Register switch
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              Text(
                'Belum memiliki akun? ',
                style: GoogleFonts.inter(
                  color: const Color(0xFF64748B),
                  fontSize: 13,
                ),
              ),
              GestureDetector(
                onTap: () => context.pushReplacement('/register'),
                child: Text(
                  'Daftar',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Email Field
          AuthTextField(
            controller: _emailController,
            label: 'Email',
            hint: 'Contoh: nama@email.com',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty) return 'Email wajib diisi';
              if (!val.contains('@')) return 'Email tidak valid';
              return null;
            },
          ),

          // Password Field
          AuthTextField(
            controller: _passwordController,
            label: 'Kata Sandi',
            hint: '••••••••',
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
              return null;
            },
          ),

          // Options Row: Ingat Saya & Lupa kata sandi
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _rememberMe,
                      onChanged: (val) =>
                          setState(() => _rememberMe = val ?? false),
                      activeColor: const Color(0xFF4D3CDD),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Ingat Saya',
                    style: GoogleFonts.inter(
                      color: const Color(0xFF475569),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: _showForgotPasswordDialog,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Lupa kata sandi?',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Action Button: "Masuk"
          AuthButton(
            label: 'Masuk',
            onPressed: _handleLogin,
            isLoading: isLoading,
          ),
          const SizedBox(height: 20),

          // Biometrics Option (Node 11:250, 11:262)
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Fitur biometrik dapat diaktifkan setelah Anda login.',
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.fingerprint_rounded,
                        color: Color(0xFF4D3CDD),
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Masuk dengan Biometrik',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Footer: "Butuh bantuan? Hubungi Support"
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              Text(
                'Butuh bantuan? ',
                style: GoogleFonts.inter(
                  color: const Color(0xFF94A3B8),
                  fontSize: 12,
                ),
              ),
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Silakan hubungi support di support@etoong.id',
                      ),
                    ),
                  );
                },
                child: Text(
                  'Hubungi Support',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF4D3CDD),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
