import 'package:flutter/material.dart';

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.trailingIcon,
    this.foregroundColor,
    this.elevation,
    this.borderRadius,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isLoading;
  final IconData? trailingIcon;
  final Color? foregroundColor;
  final double? elevation;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final ButtonStyle? style =
        (foregroundColor != null || elevation != null || borderRadius != null)
            ? ElevatedButton.styleFrom(
                foregroundColor: foregroundColor,
                elevation: elevation,
                shape: borderRadius != null
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(borderRadius!),
                      )
                    : null,
              )
            : null;

    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: style,
      child: isLoading
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 3),
            )
          : trailingIcon != null
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: Text(label)),
                    const SizedBox(width: 8),
                    Icon(trailingIcon, size: 20),
                  ],
                )
              : Text(label),
    );
  }
}
