import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../core/constants/app_strings.dart';
import '../core/routes/app_routes.dart';
import '../core/theme/app_theme.dart';

enum AppNavTab { home, describeScene, settings }

class _NavItemConfig {
  const _NavItemConfig({
    required this.tab,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final AppNavTab tab;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class AppNavBar extends StatelessWidget {
  const AppNavBar({
    super.key,
    this.currentTab,
    this.onActiveTabTap,
    this.activeTabHint,
  });

  final AppNavTab? currentTab;
  final VoidCallback? onActiveTabTap;
  final String? activeTabHint;

  static const List<_NavItemConfig> _items = [
    _NavItemConfig(
      tab: AppNavTab.home,
      label: AppStrings.home,
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _NavItemConfig(
      tab: AppNavTab.describeScene,
      label: AppStrings.describeScene,
      icon: Icons.visibility_outlined,
      selectedIcon: Icons.visibility_rounded,
    ),
    _NavItemConfig(
      tab: AppNavTab.settings,
      label: AppStrings.settings,
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
    ),
  ];

  void _handleTap(BuildContext context, AppNavTab target) {
    if (target == currentTab) {
      if (onActiveTabTap != null) {
        onActiveTabTap!();
        return;
      }
      final String? currentRouteName = ModalRoute.of(context)?.settings.name;
      if (target == AppNavTab.describeScene &&
          currentRouteName == AppRoutes.sceneDescription) {
        final AppServices? services = AppScope.maybeOf(context);
        if (services != null) {
          unawaited(services.tts.stop());
        }
        unawaited(
          Navigator.pushReplacementNamed(context, AppRoutes.sceneCapture),
        );
      }
      return;
    }

    final AppServices? services = AppScope.maybeOf(context);
    if (services != null) {
      unawaited(services.tts.stop());
    }

    final NavigatorState navigator = Navigator.of(context);
    if (target == AppNavTab.home) {
      if (navigator.canPop()) {
        navigator.popUntil(
          (Route<dynamic> route) =>
              route.settings.name == AppRoutes.home || route.isFirst,
        );
      } else {
        unawaited(navigator.pushReplacementNamed(AppRoutes.home));
      }
      return;
    }

    final String targetRoute = switch (target) {
      AppNavTab.home => AppRoutes.home,
      AppNavTab.describeScene => AppRoutes.sceneCapture,
      AppNavTab.settings => AppRoutes.settings,
    };

    if (currentTab == AppNavTab.home) {
      unawaited(navigator.pushNamed(targetRoute));
    } else if (navigator.canPop()) {
      navigator.popUntil(
        (Route<dynamic> route) =>
            route.settings.name == AppRoutes.home || route.isFirst,
      );
      unawaited(navigator.pushNamed(targetRoute));
    } else {
      unawaited(navigator.pushReplacementNamed(targetRoute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final bool highContrast =
        (theme.extension<AppThemeFlags>()?.highContrast ?? false) ||
            MediaQuery.highContrastOf(context);

    final Color barBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color topBorderColor =
        highContrast ? scheme.outline : scheme.outlineVariant;
    final Color activeBg = scheme.primaryContainer;
    final Color activeFg = scheme.onPrimaryContainer;
    final Color inactiveFg =
        highContrast ? scheme.onSurface : scheme.onSurfaceVariant;
    final Color focusRingColor =
        highContrast ? scheme.onSurface : scheme.primary;

    return Semantics(
      explicitChildNodes: true,
      child: Material(
        color: barBg,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: topBorderColor,
                width: highContrast ? 2.0 : 1.0,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1.0,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: List<Widget>.generate(_items.length, (index) {
                        final _NavItemConfig item = _items[index];
                        final bool isSelected = currentTab == item.tab;
                        final String? tapHint = isSelected
                            ? activeTabHint
                            : 'Open ${item.label}';
                        return Expanded(
                          child: _NavBarButton(
                            label: item.label,
                            semanticLabel:
                                '${item.label}, Tab ${index + 1} of ${_items.length}',
                            onTapHint: tapHint,
                            icon: isSelected ? item.selectedIcon : item.icon,
                            selected: isSelected,
                            activeBg: activeBg,
                            activeFg: activeFg,
                            inactiveFg: inactiveFg,
                            focusRingColor: focusRingColor,
                            outlineColor: scheme.outline,
                            highContrast: highContrast,
                            onTap: () => _handleTap(context, item.tab),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBarButton extends StatefulWidget {
  const _NavBarButton({
    required this.label,
    required this.semanticLabel,
    required this.onTapHint,
    required this.icon,
    required this.selected,
    required this.activeBg,
    required this.activeFg,
    required this.inactiveFg,
    required this.focusRingColor,
    required this.outlineColor,
    required this.highContrast,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final String? onTapHint;
  final IconData icon;
  final bool selected;
  final Color activeBg;
  final Color activeFg;
  final Color inactiveFg;
  final Color focusRingColor;
  final Color outlineColor;
  final bool highContrast;
  final VoidCallback onTap;

  @override
  State<_NavBarButton> createState() => _NavBarButtonState();
}

class _NavBarButtonState extends State<_NavBarButton> {
  final WidgetStatesController _statesController = WidgetStatesController();

  @override
  void dispose() {
    _statesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color fgColor = widget.selected ? widget.activeFg : widget.inactiveFg;

    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _statesController,
      builder: (context, states, _) {
        final bool isFocused = states.contains(WidgetState.focused);
        final BorderSide idleSide = widget.highContrast && widget.selected
            ? BorderSide(color: widget.outlineColor, width: 2.0)
            : BorderSide.none;

        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isFocused ? widget.focusRingColor : Colors.transparent,
              width: 2.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4.5),
            child: Semantics(
              container: true,
              button: true,
              selected: widget.selected,
              label: widget.semanticLabel,
              onTapHint: widget.onTapHint,
              child: Material(
                color: widget.selected ? widget.activeBg : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: idleSide,
                ),
                child: InkWell(
                  statesController: _statesController,
                  borderRadius: BorderRadius.circular(14),
                  onTap: widget.onTap,
                  child: ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(widget.icon, size: 24, color: fgColor),
                            const SizedBox(height: 3),
                            Text(
                              widget.label,
                              softWrap: true,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: widget.selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: fgColor,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
