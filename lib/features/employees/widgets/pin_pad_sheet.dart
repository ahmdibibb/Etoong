import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../widgets/sheet_surface.dart';
import '../../pin/widgets/pin_pad.dart';

/// Meminta PIN 6 digit lewat PinPad. Mengembalikan null bila dibatalkan.
Future<String?> showPinPadSheet({
  required BuildContext context,
  required String title,
  String? subtitle,
  bool submitOnComplete = false,
}) {
  return showAdaptiveSheet<String>(
    context: context,
    builder: (context) => SheetSurface(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: AppTheme.spacingLg,
          right: AppTheme.spacingLg,
          top: AppTheme.spacingLg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppTheme.spacingLg,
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
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppTheme.spacingMd),
            PinPad(
              submitOnComplete: submitOnComplete,
              onPinSubmitted: (pin) {
                if (ModalRoute.of(context)?.isCurrent == true) {
                  Navigator.pop(context, pin);
                }
              },
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    ),
  );
}
