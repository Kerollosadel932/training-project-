import 'package:flutter/material.dart';

import '../core/constants/app_dimens.dart';
import '../core/constants/app_strings.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

class AuthTabs extends StatelessWidget {
  const AuthTabs({super.key, required this.isLogin, required this.onChanged});

  final bool isLogin;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final bool highContrast =
        theme.extension<AppThemeFlags>()?.highContrast ?? false;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isLight && !highContrast
            ? const Color(0xFFF1F3F9)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppDimens.tabRadius),
        border: highContrast
            ? Border.all(color: scheme.outline, width: 1.5)
            : null,
        boxShadow: highContrast
            ? null
            : [
                BoxShadow(
                  color: AppColors.navy.withValues(
                    alpha: isLight ? 0.08 : 0.30,
                  ),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Row(
        children: [
          _TabItem(
            label: AppStrings.logIn,
            selected: isLogin,
            onTap: () => onChanged(true),
          ),
          _TabItem(
            label: AppStrings.register,
            selected: !isLogin,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final bool highContrast =
        theme.extension<AppThemeFlags>()?.highContrast ?? false;

    final Color activeColor =
        isLight && !highContrast ? const Color(0xFF0A2663) : scheme.primary;
    final Color inactiveTextColor = isLight && !highContrast
        ? const Color(0xFF6B7792)
        : scheme.onSurfaceVariant;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppDimens.tabRadius),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? activeColor : Colors.transparent,
                borderRadius: BorderRadius.circular(AppDimens.tabRadius),
                boxShadow: selected && !highContrast
                    ? [
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.20),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? scheme.onPrimary : inactiveTextColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
