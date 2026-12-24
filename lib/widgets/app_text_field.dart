import 'package:flutter/material.dart';

import '../core/constants/app_dimens.dart';
import '../core/theme/app_theme.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.icon,
    required this.controller,
    required this.validator,
    this.isPassword = false,
    this.keyboardType,
    this.textInputAction,
    this.onFieldSubmitted,
    this.hintText,
    this.borderRadius = AppDimens.radius,
    this.subtleChrome = false,
  });

  final String label;
  final IconData icon;
  final TextEditingController controller;
  final String? Function(String?) validator;
  final bool isPassword;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final String? hintText;
  final double borderRadius;
  final bool subtleChrome;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final bool highContrast =
        theme.extension<AppThemeFlags>()?.highContrast ?? false;

    final bool useSubtle = widget.subtleChrome && !highContrast;
    final Color labelColor =
        useSubtle ? scheme.onSurface : scheme.primary;
    final Color iconColor = useSubtle
        ? (isLight ? const Color(0xFF8A94A8) : scheme.onSurfaceVariant)
        : scheme.primary;
    final Color idleBorderColor = useSubtle
        ? (isLight ? const Color(0xFFB5BED0) : scheme.outlineVariant)
        : scheme.primary;

    final OutlineInputBorder idleBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      borderSide: BorderSide(color: idleBorderColor, width: 1.4),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: labelColor,
            fontSize: useSubtle ? 13.5 : null,
            fontWeight: useSubtle ? FontWeight.w700 : null,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: widget.controller,
          validator: widget.validator,
          obscureText: widget.isPassword && _hidden,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          decoration: InputDecoration(
            hintText: widget.hintText,
            hintStyle: TextStyle(
              color: isLight
                  ? const Color(0xFF8E98AB)
                  : scheme.onSurfaceVariant.withValues(alpha: 0.72),
              fontWeight: FontWeight.w400,
            ),
            contentPadding: useSubtle
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 15)
                : null,
            enabledBorder: useSubtle ? idleBorder : null,
            border: useSubtle ? idleBorder : null,
            focusedBorder: useSubtle
                ? idleBorder.copyWith(
                    borderSide: BorderSide(color: scheme.primary, width: 2),
                  )
                : null,
            errorBorder: useSubtle
                ? idleBorder.copyWith(
                    borderSide: BorderSide(color: scheme.error, width: 1.5),
                  )
                : null,
            focusedErrorBorder: useSubtle
                ? idleBorder.copyWith(
                    borderSide: BorderSide(color: scheme.error, width: 2),
                  )
                : null,
            prefixIcon: Icon(widget.icon, color: iconColor),
            suffixIcon: widget.isPassword
                ? IconButton(
                    tooltip: _hidden ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: iconColor,
                    ),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}
