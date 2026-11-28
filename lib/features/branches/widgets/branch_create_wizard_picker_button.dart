import 'package:flutter/material.dart';

class BranchCreateWizardPickerButton extends StatelessWidget {
  const BranchCreateWizardPickerButton({
    super.key,
    required this.label,
    this.value,
    this.onPressed,
  });

  final String label;
  final String? value;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        alignment: Alignment.centerLeft,
      ),
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                if (value case final value?)
                  Text(value, style: Theme.of(context).textTheme.bodyLarge),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.expand_more),
        ],
      ),
    );
  }
}
