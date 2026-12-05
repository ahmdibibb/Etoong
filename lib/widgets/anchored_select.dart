import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Satu opsi untuk [AnchoredSelect].
class AnchoredSelectOption<T> {
  const AnchoredSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
  });

  final T value;
  final String label;
  final String? subtitle;
}

/// Pemilih satu nilai berbasis Material 3 [MenuAnchor] yang menempel di bawah
/// kolomnya (T4 / U1-4).
class AnchoredSelect<T> extends StatefulWidget {
  const AnchoredSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Pilih…',
    this.enabled = true,
  });

  final String label;
  final T? value;
  final List<AnchoredSelectOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String placeholder;
  final bool enabled;

  @override
  State<AnchoredSelect<T>> createState() => _AnchoredSelectState<T>();
}

class _AnchoredSelectState<T> extends State<AnchoredSelect<T>> {
  final MenuController _controller = MenuController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  AnchoredSelectOption<T>? get _selectedOption {
    for (final option in widget.options) {
      if (option.value == widget.value) return option;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final canOpen =
        widget.enabled && widget.onChanged != null && widget.options.isNotEmpty;
    final selected = _selectedOption;
    final displayText = selected?.label ?? widget.placeholder;
    final hasSelection = selected != null;
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxMenuHeight = math.max(160.0, math.min(320.0, screenHeight * 0.42));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label.isNotEmpty) ...[
          Text(
            widget.label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final fieldWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 280.0;

            return MenuAnchor(
              controller: _controller,
              childFocusNode: _focusNode,
              alignmentOffset: const Offset(0, 4),
              style: MenuStyle(
                backgroundColor: const WidgetStatePropertyAll(
                  AppColors.surface,
                ),
                surfaceTintColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                elevation: const WidgetStatePropertyAll(6),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(vertical: 4),
                ),
                minimumSize: WidgetStatePropertyAll(Size(fieldWidth, 0)),
                maximumSize: WidgetStatePropertyAll(
                  Size(fieldWidth, maxMenuHeight + 16),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              menuChildren: [
                for (final option in widget.options)
                  SizedBox(
                    width: fieldWidth,
                    child: _AnchoredSelectMenuItem<T>(
                      option: option,
                      selected: option.value == widget.value,
                      onSelected: () {
                        widget.onChanged?.call(option.value);
                      },
                    ),
                  ),
              ],
              builder: (context, controller, child) {
                final highlighted =
                    canOpen && (controller.isOpen || _focusNode.hasFocus);
                final semanticLabel = widget.label.isEmpty
                    ? displayText
                    : '${widget.label}: $displayText';
                return Semantics(
                  button: true,
                  enabled: canOpen,
                  label: semanticLabel,
                  child: Material(
                    color: canOpen ? AppColors.surface : AppColors.surfaceMuted,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      side: BorderSide(
                        color: highlighted
                            ? AppColors.primary
                            : canOpen
                            ? AppColors.textSecondary
                            : AppColors.border,
                        width: highlighted ? 1.5 : 1,
                      ),
                    ),
                    child: InkWell(
                      key: const ValueKey('anchored-select-trigger'),
                      focusNode: _focusNode,
                      onFocusChange: (_) => setState(() {}),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      onTap: !canOpen
                          ? null
                          : () {
                              if (controller.isOpen) {
                                controller.close();
                              } else {
                                controller.open();
                              }
                            },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  displayText,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: !canOpen
                                        ? AppColors.primarySoft
                                        : hasSelection
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary,
                                    fontWeight: hasSelection
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                controller.isOpen
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: canOpen
                                    ? AppColors.textSecondary
                                    : AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _AnchoredSelectMenuItem<T> extends StatelessWidget {
  const _AnchoredSelectMenuItem({
    required this.option,
    required this.selected,
    required this.onSelected,
  });

  final AnchoredSelectOption<T> option;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MenuItemButton(
      onPressed: onSelected,
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
        backgroundColor: WidgetStatePropertyAll(
          selected ? AppColors.accentSurface : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  option.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (option.subtitle != null && option.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    option.subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (selected) ...[
            const SizedBox(width: 8),
            const Icon(Icons.check_rounded, size: 18, color: AppColors.accent),
          ],
        ],
      ),
    );
  }
}
