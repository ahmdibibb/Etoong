import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/adaptive_modal.dart';
import '../../pin/widgets/pin_pad.dart';

/// Meminta PIN 6 digit lewat PinPad. Mengembalikan null bila dibatalkan.
Future<String?> showPinPadSheet({
  required BuildContext context,
  required String title,
  String? subtitle,
}) {
  return showAdaptiveSheet<String>(
    context: context,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        left: AppTheme.spacingMd,
        right: AppTheme.spacingMd,
        top: AppTheme.spacingMd,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppTheme.spacingMd,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppTheme.spacingSm),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ],
          const SizedBox(height: AppTheme.spacingMd),
          PinPad(onPinSubmitted: (pin) => Navigator.pop(context, pin)),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
        ],
      ),
    ),
  );
}
