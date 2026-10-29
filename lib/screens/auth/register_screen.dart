import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_provider.dart';
import '../../config/app_theme.dart';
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
  final _formKey = GlobalKey<FormState>();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    if (_passwordController.text != _confirmController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password dan Konfirmasi Password tidak cocok.'),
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
            'Registrasi berhasil! Silakan login untuk melanjutkan.',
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
    final isTablet = context.isTablet;

    final formContent = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: isTablet ? 12 : 20),
          const Center(child: AuthLogo()),
          SizedBox(height: isTablet ? 30 : 40),

          // Fields
          AuthTextField(
            controller: _nameController,
            hint: 'Full Name',
            prefixIcon: Icons.person_outline,
            validator: (val) {
              if (val == null || val.isEmpty) return 'Nama wajib diisi';
              return null;
            },
          ),
          AuthTextField(
            controller: _emailController,
            hint: 'Email',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.isEmpty) return 'Email wajib diisi';
              if (!val.contains('@')) return 'Email tidak valid';
              return null;
            },
          ),
          AuthTextField(
            controller: _passwordController,
            hint: 'Password',
            prefixIcon: Icons.lock_outline,
            isPassword: true,
            obscureText: _obscurePassword,
            onToggleVisibility: () {
              setState(() => _obscurePassword = !_obscurePassword);
            },
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Password wajib diisi';
              }
              if (val.length < 6) {
                return 'Password minimal 6 karakter';
              }
              return null;
            },
          ),
          AuthTextField(
            controller: _confirmController,
            hint: 'Confirm Password',
            prefixIcon: Icons.lock_outline,
            isPassword: true,
            obscureText: _obscureConfirm,
            onToggleVisibility: () {
              setState(() => _obscureConfirm = !_obscureConfirm);
            },
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Konfirmasi Password wajib diisi';
              }
              if (val != _passwordController.text) {
                return 'Password tidak cocok';
              }
              return null;
            },
          ),

          SizedBox(height: isTablet ? 24 : 32),

          AuthButton(
            label: 'Sign Up',
            onPressed: _handleRegister,
            isLoading: isLoading,
          ),

          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                "Sudah punya akun? ",
                style: TextStyle(fontSize: 14, color: Colors.black87),
              ),
              GestureDetector(
                onTap: () => context.pushReplacement('/login'),
                child: const Text(
                  'Masuk',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE5B8E8),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: isTablet ? 28 : 40,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.kMaxAuthWidth,
              ),
              child: isTablet
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 36,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0C000000),
                            blurRadius: 24,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: formContent,
                    )
                  : formContent,
            ),
          ),
        ),
      ),
    );
  }
}
