import 'package:flutter/material.dart';
import '../../services/app_haptics.dart';

/// A single settings entry style for phone, tablet, and car layouts.
class AppSettingsButton extends StatelessWidget {
  const AppSettingsButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: '设置',
      onPressed: () {
        AppHaptics.lightImpact();
        onPressed();
      },
      style: IconButton.styleFrom(
        foregroundColor: scheme.primary,
        backgroundColor: scheme.primaryContainer.withValues(alpha: .58),
        minimumSize: const Size.square(44),
        maximumSize: const Size.square(44),
        padding: const EdgeInsets.all(10),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.primary.withValues(alpha: .14)),
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      icon: const Icon(Icons.settings_outlined, size: 22),
    );
  }
}
