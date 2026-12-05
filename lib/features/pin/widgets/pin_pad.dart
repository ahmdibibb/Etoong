import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';

/// PIN pad angka 6 digit yang dipakai ulang: buat PIN, ganti PIN, lupa PIN,
/// dan absensi. Menampilkan titik, tombol angka, hapus, dan pesan status.
class PinPad extends StatefulWidget {
  final FutureOr<void> Function(String) onPinSubmitted;
  final int maxLength;
  final int minLength;
  final bool isLoading;
  final bool enabled;
  final bool submitOnComplete;
  final String? statusMessage;
  final VoidCallback? onStatusShown;
  final FocusNode? firstDigitFocus;
  final ValueChanged<bool>? onHasInputChanged;

  const PinPad({
    super.key,
    required this.onPinSubmitted,
    this.maxLength = 6,
    this.minLength = 6,
    this.isLoading = false,
    this.enabled = true,
    this.submitOnComplete = false,
    this.statusMessage,
    this.onStatusShown,
    this.firstDigitFocus,
    this.onHasInputChanged,
  });

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _submitting = false;

  bool get _busy => widget.isLoading || _submitting;
  bool get _acceptsInput => widget.enabled && !_busy;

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
  void didUpdateWidget(covariant PinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.statusMessage != null &&
        oldWidget.statusMessage == null &&
        !MediaQuery.disableAnimationsOf(context)) {
      _triggerShake();
    }
  }

  void _triggerShake() {
    _shakeController.forward().then((_) {
      _shakeController.reset();
    });
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  void _onDigitPressed(String digit) {
    if (!_acceptsInput) return;
    if (_pin.length >= widget.maxLength) return;
    // Pesan lama hilang begitu pengguna mulai mengetik lagi.
    if (widget.statusMessage != null) widget.onStatusShown?.call();
    setState(() => _pin += digit);
    widget.onHasInputChanged?.call(true);
    if (widget.submitOnComplete && _pin.length == widget.maxLength) {
      _onSubmitPressed();
    }
  }

  void _onDeletePressed() {
    if (!_acceptsInput) return;
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
    widget.onHasInputChanged?.call(_pin.isNotEmpty);
  }

  void _clear() {
    if (!_acceptsInput || _pin.isEmpty) return;
    setState(() => _pin = '');
    widget.onHasInputChanged?.call(false);
  }

  Future<void> _onSubmitPressed() async {
    if (!_acceptsInput) return;
    if (_pin.length < widget.minLength) return;
    final pin = _pin;
    setState(() {
      _pin = '';
      _submitting = true;
    });
    widget.onHasInputChanged?.call(false);
    try {
      await widget.onPinSubmitted(pin);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildPinDots(),
            const SizedBox(height: 8),
            _buildStatus(),
            const SizedBox(height: 16),
            _buildKeypad(),
            if (!widget.submitOnComplete) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _acceptsInput && _pin.length >= widget.minLength
                      ? _onSubmitPressed
                      : null,
                  child: const Text('Lanjut'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPinDots() {
    final hasError = widget.statusMessage != null;
    return AnimatedBuilder(
      animation: _shakeAnimation,
      builder: (context, child) {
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
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(
            color: hasError ? AppColors.error : AppColors.border,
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
                      ? (hasError ? AppColors.error : AppColors.primary)
                      : Colors.transparent,
                  border: Border.all(
                    color: isFilled
                        ? (hasError ? AppColors.error : AppColors.primary)
                        : AppColors.textSecondary,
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

  Widget _buildStatus() {
    final message = widget.statusMessage;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 20),
      child: _busy
          ? Semantics(
              label: 'Memeriksa PIN',
              liveRegion: true,
              child: const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : message != null
          ? Semantics(
              liveRegion: true,
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.onErrorSurface,
                ),
              ),
            )
          : (_pin.isNotEmpty && _pin.length < widget.minLength
                ? Text(
                    'Minimal ${widget.minLength} digit',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  )
                : const SizedBox.shrink()),
    );
  }

  Widget _buildKeypad() {
    final canErase = _pin.isNotEmpty && _acceptsInput;
    final eraseColor = canErase ? AppColors.textPrimary : AppColors.textSecondary;

    return Column(
      children: [
        _buildKeypadRow(['1', '2', '3']),
        const SizedBox(height: 10),
        _buildKeypadRow(['4', '5', '6']),
        const SizedBox(height: 10),
        _buildKeypadRow(['7', '8', '9']),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildKeypadButton(
                label: 'Hapus semua',
                onTap: canErase ? _clear : null,
                child: ExcludeSemantics(
                  child: Text(
                    'C',
                    style: TextStyle(fontSize: 20, color: eraseColor),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _buildDigitButton('0')),
            const SizedBox(width: 10),
            Expanded(
              child: _buildKeypadButton(
                label: 'Hapus digit',
                onTap: canErase ? _onDeletePressed : null,
                child: Icon(
                  Icons.backspace_outlined,
                  color: eraseColor,
                  size: 22,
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
            padding: EdgeInsets.only(left: entry.key > 0 ? 10 : 0),
            child: _buildDigitButton(entry.value),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDigitButton(String digit) {
    return _buildKeypadButton(
      focusNode: digit == '1' ? widget.firstDigitFocus : null,
      onTap: _acceptsInput ? () => _onDigitPressed(digit) : null,
      child: Text(
        digit,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: _acceptsInput ? AppColors.textPrimary : AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildKeypadButton({
    required VoidCallback? onTap,
    required Widget child,
    FocusNode? focusNode,
    String? label,
  }) {
    final button = Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: InkWell(
        onTap: onTap,
        focusNode: focusNode,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        splashColor: AppColors.primary.withValues(alpha: 0.1),
        focusColor: AppColors.accentSurface,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppColors.border),
          ),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
    return label == null ? button : Tooltip(message: label, child: button);
  }
}
