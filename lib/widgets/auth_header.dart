import 'package:flutter/material.dart';

import '../core/constants/app_dimens.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import 'brand_name.dart';

class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    this.title,
    this.subtitle,
    this.topPadding,
    this.subtitleGap,
    this.bottomPadding = 48,
  });

  final Widget? title;
  final Widget? subtitle;
  final double? topPadding;
  final double? subtitleGap;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool highContrast =
        theme.extension<AppThemeFlags>()?.highContrast ?? false;
    final bool hasTitle = title != null;
    final double resolvedTopPadding = topPadding ?? (hasTitle ? 32 : 36);
    final double eyeSize = hasTitle ? 76 : 80;

    final BoxDecoration decoration = highContrast
        ? BoxDecoration(color: theme.colorScheme.primaryContainer)
        : const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF07163E),
                Color(0xFF0A215C),
                Color(0xFF0C2E7B),
              ],
              stops: [0.0, 0.55, 1.0],
            ),
          );

    return Container(
      width: double.infinity,
      decoration: decoration,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppDimens.maxContentWidth,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppDimens.padding,
                resolvedTopPadding,
                AppDimens.padding,
                bottomPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _GuidePathEyeMark(size: eyeSize),
                  const SizedBox(height: 10),
                  BrandName(
                    guideColor: AppColors.white,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: hasTitle ? 26 : 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (hasTitle) ...[
                    const SizedBox(height: 20),
                    title!,
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      subtitle!,
                    ],
                  ] else if (subtitle != null) ...[
                    SizedBox(height: subtitleGap ?? 16),
                    subtitle!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GuidePathEyeMark extends StatelessWidget {
  const _GuidePathEyeMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size * 1.15,
        height: size * 0.72,
        child: const CustomPaint(
          painter: _GuidePathEyePainter(),
        ),
      ),
    );
  }
}

class _GuidePathEyePainter extends CustomPainter {
  const _GuidePathEyePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);

    // Subtle soft glow behind the eye emblem.
    final Paint glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.white.withValues(alpha: 0.22),
          AppColors.white.withValues(alpha: 0.0),
        ],
      ).createShader(
        Rect.fromCircle(center: center, radius: w * 0.62),
      );
    canvas.drawCircle(center, w * 0.62, glowPaint);

    // White almond eye silhouette.
    final Path eyePath = Path()
      ..moveTo(w * 0.05, h * 0.5)
      ..quadraticBezierTo(w * 0.28, h * -0.02, w * 0.5, h * -0.02)
      ..quadraticBezierTo(w * 0.72, h * -0.02, w * 0.95, h * 0.5)
      ..quadraticBezierTo(w * 0.72, h * 1.02, w * 0.5, h * 1.02)
      ..quadraticBezierTo(w * 0.28, h * 1.02, w * 0.05, h * 0.5)
      ..close();

    canvas.drawPath(
      eyePath,
      Paint()
        ..color = AppColors.white
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // Golden-yellow circular iris.
    final double irisRadius = h * 0.36;
    canvas.drawCircle(
      center,
      irisRadius,
      Paint()
        ..color = AppColors.yellow
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // Three dark-navy soundwave bars inside the iris.
    final Paint barPaint = Paint()
      ..color = const Color(0xFF0A215C)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final double barWidth = w * 0.068;
    final double gap = w * 0.04;
    final double centerBarHeight = h * 0.44;
    final double sideBarHeight = h * 0.25;
    final Radius radius = Radius.circular(barWidth / 2);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center.dx - barWidth - gap, center.dy + h * 0.01),
          width: barWidth,
          height: sideBarHeight,
        ),
        radius,
      ),
      barPaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center,
          width: barWidth,
          height: centerBarHeight,
        ),
        radius,
      ),
      barPaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center.dx + barWidth + gap, center.dy - h * 0.01),
          width: barWidth,
          height: sideBarHeight * 1.05,
        ),
        radius,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GuidePathEyePainter oldDelegate) => false;
}
