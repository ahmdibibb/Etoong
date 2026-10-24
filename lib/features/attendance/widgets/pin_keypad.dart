import 'dart:math';
import 'package:flutter/material.dart';

import '../../../config/luxury_theme.dart';
import '../../../config/app_theme.dart';

/// Widget keypad angka custom untuk input PIN karyawan.
/// Lebih cepat dari keyboard sistem — tap langsung.
///
/// Layout:
/// ```
/// [1] [2] [3]
/// [4] [5] [6]
/// [7] [8] [9]
/// [X] [0] [✓]
/// ```
class PinKeypad extends StatefulWidget {
  /// Callback saat PIN dikonfirmasi (tekan ✓)
  final ValueChanged<String> onPinSubmitted;

  /// Panjang maksimal PIN (default 6 digit)
  final int maxLength;

  /// Panjang minimal PIN (default 4 digit)
  final int minLength;

  /// Apakah sedang loading (disable keypad)
  final bool isLoading;

  /// Pesan error — jika tidak null, tampilkan dan trigger shake
  final String? errorMessage;

  /// Callback saat error sudah ditampilkan (untuk reset error di parent)
  final VoidCallback? onErrorShown;

  const PinKeypad({
    super.key,
    required this.onPinSubmitted,
    this.maxLength = 6,
    this.minLength = 4,
    this.isLoading = false,
    this.errorMessage,
    this.onErrorShown,
  });

  @override
  State<PinKeypad> createState() => _PinKeypadState();
}

class _PinKeypadState extends State<PinKeypad>
    with SingleTickerProviderStateMixin {
  String _pin = '';

  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _shakeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn),
    );
  }

  @override
  void didUpdateWidget(covariant PinKeypad oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Trigger shake dan reset saat errorMessage berubah dari null ke sesuatu
    if (widget.errorMessage != null && oldWidget.errorMessage == null) {
      _triggerShake();
    }
  }

  void _triggerShake() {
    _shakeController.forward().then((_) {
      _shakeController.reset();
      setState(() => _pin = '');
      widget.onErrorShown?.call();
    });
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  void _onDigitPressed(String digit) {
    if (widget.isLoading) return;
    if (_pin.length >= widget.maxLength) return;
    setState(() => _pin += digit);
  }

  void _onDeletePressed() {
    if (widget.isLoading) return;
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _onSubmitPressed() {
    if (widget.isLoading) return;
    if (_pin.length < widget.minLength) return;
    widget.onPinSubmitted(_pin);
  }

  /// Reset PIN dari luar (misalnya setelah berhasil clock in/out)
  void resetPin() {
    setState(() => _pin = '');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ─── PIN Dots Display ───
        _buildPinDots(),

        const SizedBox(height: 8),

        // ─── Error Message ───
        _buildErrorMessage(),

        const SizedBox(height: 16),

        // ─── Keypad Grid ───
        _buildKeypad(),
      ],
    );
  }

  Widget _buildPinDots() {
    return AnimatedBuilder(
      animation: _shakeAnimation,
      builder: (context, child) {
        // Shake horizontal effect
        final shakeOffset = sin(_shakeAnimation.value * pi * 4) * 8;
        return Transform.translate(
          offset: Offset(shakeOffset, 0),
          child: child,
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spacingLg,
          vertical: AppTheme.spacingMd,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(
            color: widget.errorMessage != null
                ? AppColors.error
                : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.maxLength, (index) {
            final isFilled = index < _pin.length;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isFilled
                      ? (widget.errorMessage != null
                          ? AppColors.error
                          : AppColors.goldBase)
                      : Colors.transparent,
                  border: Border.all(
                    color: isFilled
                        ? (widget.errorMessage != null
                            ? AppColors.error
                            : AppColors.goldBase)
                        : AppColors.textMuted,
                    width: 2,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildErrorMessage() {
    return SizedBox(
      height: 20,
      child: widget.errorMessage != null
          ? Text(
              widget.errorMessage!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.error,
              ),
            )
          : (_pin.isNotEmpty && _pin.length < widget.minLength
              ? Text(
                  'Minimal ${widget.minLength} digit',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                )
              : const SizedBox.shrink()),
    );
  }

  Widget _buildKeypad() {
    final canSubmit = _pin.length >= widget.minLength && !widget.isLoading;

    return Column(
      children: [
        _buildKeypadRow(['1', '2', '3']),
        const SizedBox(height: 10),
        _buildKeypadRow(['4', '5', '6']),
        const SizedBox(height: 10),
        _buildKeypadRow(['7', '8', '9']),
        const SizedBox(height: 10),
        // Baris terakhir: [X] [0] [✓]
        Row(
          children: [
            Expanded(
              child: _buildKeypadButton(
                onTap: _pin.isNotEmpty ? _onDeletePressed : null,
                child: Icon(
                  Icons.backspace_outlined,
                  color: _pin.isNotEmpty
                      ? AppColors.textSecondary
                      : AppColors.textMuted,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildDigitButton('0'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildKeypadButton(
                onTap: canSubmit ? _onSubmitPressed : null,
                backgroundColor: canSubmit
                    ? AppColors.goldBase
                    : AppColors.surfaceLight,
                child: widget.isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        Icons.check_rounded,
                        color: canSubmit ? Colors.white : AppColors.textMuted,
                        size: 26,
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeypadRow(List<String> digits) {
    return Row(
      children: digits.asMap().entries.map((entry) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: entry.key > 0 ? 10 : 0,
            ),
            child: _buildDigitButton(entry.value),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDigitButton(String digit) {
    return _buildKeypadButton(
      onTap: widget.isLoading ? null : () => _onDigitPressed(digit),
      child: Text(
        digit,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildKeypadButton({
    required VoidCallback? onTap,
    required Widget child,
    Color? backgroundColor,
  }) {
    return Material(
      color: backgroundColor ?? AppColors.surface,
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        splashColor: AppColors.goldBase.withValues(alpha: 0.1),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: AppColors.border),
          ),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}
