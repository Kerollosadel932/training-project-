import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/safety_banner.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _speakWelcome(BuildContext context) async {
    await AppScope.of(context).tts.speak(AppStrings.welcomeSpokenMessage);
  }

  Future<void> _logout(BuildContext context) async {
    final AppServices services = AppScope.of(context);
    await services.tts.stop();
    await services.auth.logout();
    if (!context.mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.auth,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color navy = Theme.of(context).colorScheme.onSurface;
    final Color primary = Theme.of(context).colorScheme.primary;
    final Color surface = Theme.of(context).colorScheme.surface;
    final bool highContrast = navy == AppColors.black;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.visibility_outlined,
                            color: AppColors.white,
                            size: 28,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            AppStrings.sightPath,
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: navy,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: AppStrings.logout,
                        onPressed: () => _logout(context),
                        icon: Icon(Icons.logout, color: navy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    label: AppStrings.readyPrompt,
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: highContrast ? navy : const Color(0xFF7A8CB8),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.volume_up, color: navy, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              AppStrings.readyPrompt,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PrimaryFeatureCard(
                    title: AppStrings.describeScene,
                    subtitle: AppStrings.describeSceneSubtitle,
                    icon: Icons.visibility_outlined,
                    backgroundColor: primary,
                    focusBorderColor: navy,
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.sceneCapture,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PrimaryFeatureCard(
                    title: AppStrings.readText,
                    subtitle: AppStrings.readTextSubtitle,
                    icon: Icons.description,
                    backgroundColor: AppColors.teal,
                    focusBorderColor: navy,
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.textCapture,
                    ),
                  ),
                  const SizedBox(height: 14),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _OutlinedActionButton(
                            label: AppStrings.settings,
                            icon: Icons.settings,
                            borderColor: navy,
                            foregroundColor: navy,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.settings,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _OutlinedActionButton(
                            label: AppStrings.help,
                            icon: Icons.help_outline,
                            borderColor: navy,
                            foregroundColor: navy,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.help,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _OutlinedActionButton(
                    label: AppStrings.hearWelcomeAgain,
                    icon: Icons.volume_up,
                    borderColor: navy,
                    foregroundColor: navy,
                    onTap: () => _speakWelcome(context),
                  ),
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _OutlinedActionButton(
                            label: AppStrings.emergencyAssistance,
                            icon: Icons.sos,
                            borderColor: AppColors.red,
                            foregroundColor: AppColors.red,
                            backgroundColor: AppColors.softRed,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.emergency,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _OutlinedActionButton(
                            label: AppStrings.documentManager,
                            icon: Icons.folder_copy_outlined,
                            borderColor: primary,
                            foregroundColor: navy,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.documents,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _OutlinedActionButton(
                            label: AppStrings.medicineOrganizer,
                            icon: Icons.medication_outlined,
                            borderColor: primary,
                            foregroundColor: navy,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.medicineOrganizer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _OutlinedActionButton(
                            label: AppStrings.audioLibrary,
                            icon: Icons.headphones_outlined,
                            borderColor: primary,
                            foregroundColor: navy,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.audioLibrary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const SafetyBanner(
                    message: AppStrings.homeSafetyNotice,
                    outlined: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryFeatureCard extends StatelessWidget {
  const _PrimaryFeatureCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.backgroundColor,
    required this.focusBorderColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color backgroundColor;
  final Color focusBorderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          focusColor: focusBorderColor.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Row(
              children: [
                Icon(icon, color: AppColors.white, size: 46),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: AppColors.white.withValues(alpha: 0.94),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OutlinedActionButton extends StatelessWidget {
  const _OutlinedActionButton({
    required this.label,
    required this.icon,
    required this.borderColor,
    required this.foregroundColor,
    required this.onTap,
    this.backgroundColor,
  });

  final String label;
  final IconData icon;
  final Color borderColor;
  final Color foregroundColor;
  final Color? backgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color bg = backgroundColor ?? Theme.of(context).colorScheme.surface;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: foregroundColor,
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: borderColor, width: 1.8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 22, color: foregroundColor),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
