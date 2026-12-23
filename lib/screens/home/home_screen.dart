import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/audio_book.dart';
import '../../data/models/auth_user.dart';
import '../../data/models/medicine.dart';
import '../../data/models/scanned_document.dart';
import '../../services/tts_service.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/safety_banner.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _firstName;
  int? _documentCount;
  bool _speakingWelcome = false;
  bool _loadedContext = false;
  String? _documentsUid;
  StreamSubscription<AuthUser?>? _documentsAuthSubscription;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadedContext) {
      _loadedContext = true;
      final AppServices services = AppScope.of(context);
      _documentsAuthSubscription =
          services.auth.authStateChanges.listen(_onAuthChanged);
      unawaited(_refreshContext());
      if (!services.launchAnnouncementSpoken) {
        services.launchAnnouncementSpoken = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_speakLaunchAnnouncement());
        });
      }
    }
  }

  Future<void> _speakLaunchAnnouncement() async {
    final TtsService tts = AppScope.of(context).tts;
    setState(() => _speakingWelcome = true);
    try {
      await tts.speak(
        '${AppStrings.welcomeSpokenMessage} ${AppStrings.homeSafetyNotice}',
      );
    } catch (_) {
      // Keep Home usable even if TTS is unavailable.
    } finally {
      if (mounted) setState(() => _speakingWelcome = false);
    }
  }

  Future<void> _onAuthChanged(AuthUser? user) async {
    final String? uid = user?.id;
    if (uid == _documentsUid) return;
    _documentsUid = uid;
    final AppServices services = AppScope.of(context);
    if (mounted) {
      setState(() {
        _firstName = null;
        _documentCount = null;
      });
    }
    try {
      if (uid == null) {
        await services.documentRepository.clearUser();
      } else {
        await services.documentRepository.bindUser(uid);
      }
      if (mounted && uid != null) await _refreshContext();
    } catch (_) {
      // Keep the cleared state if account-scoped documents cannot be loaded.
    }
  }

  @override
  void dispose() {
    _documentsAuthSubscription?.cancel();
    super.dispose();
  }

  Future<void> _refreshContext() async {
    final AppServices services = AppScope.of(context);
    AuthUser? user;
    List<ScannedDocument> docs = const [];
    try {
      user = await services.auth.getCurrentUser();
    } catch (_) {
      user = null;
    }
    if (user != null) {
      try {
        docs = await services.documentRepository.getDocuments();
      } catch (_) {
        docs = const [];
      }
    }
    if (!mounted) return;
    final String rawName = user?.name.trim() ?? '';
    final String? parsedFirst =
        rawName.isEmpty ? null : rawName.split(RegExp(r'\s+')).first;
    setState(() {
      _firstName = (parsedFirst != null &&
              parsedFirst.isNotEmpty &&
              parsedFirst.toLowerCase() != 'user')
          ? parsedFirst
          : null;
      _documentCount = user != null ? docs.length : null;
    });
  }

  Future<void> _toggleWelcomeSpeech() async {
    final TtsService tts = AppScope.of(context).tts;
    if (_speakingWelcome && tts.state.value == TtsPlaybackState.playing) {
      _speakingWelcome = false;
      await tts.stop();
      if (mounted) setState(() {});
      return;
    }
    setState(() => _speakingWelcome = true);
    await tts.speak(AppStrings.welcomeSpokenMessage);
    if (mounted) {
      setState(() => _speakingWelcome = false);
    }
  }

  Future<void> _openRoute(String routeName) async {
    final TtsService tts = AppScope.of(context).tts;
    if (_speakingWelcome && tts.state.value == TtsPlaybackState.playing) {
      _speakingWelcome = false;
      unawaited(tts.stop());
    }
    await Navigator.pushNamed(context, routeName);
    if (mounted) {
      setState(() {});
      unawaited(_refreshContext());
    }
  }

  Future<void> _confirmAndLogout() async {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color emergencyColor = isDark ? AppColors.darkRed : AppColors.red;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out of SightPath?'),
        content: const Text(
          'You will need to sign in again to access your saved account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(
              minimumSize: const Size(88, 48),
            ),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: emergencyColor,
              foregroundColor: isDark ? AppColors.black : AppColors.white,
              minimumSize: const Size(104, 48),
            ),
            child: const Text(AppStrings.logout),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _performLogout();
  }

  Future<void> _performLogout() async {
    final AppServices services = AppScope.of(context);
    _speakingWelcome = false;
    unawaited(services.tts.stop());
    await services.auth.logout();
    await services.clearUser();
    if (!mounted) return;
    setState(() {
      _firstName = null;
      _documentCount = null;
    });
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.auth,
      (route) => false,
    );
  }

  String _documentsSubtitle() {
    final int? count = _documentCount;
    if (count == null || count == 0) {
      return AppStrings.documentManagerSubtitle;
    }
    return '$count saved ${count == 1 ? 'document' : 'documents'}';
  }

  String _medicineSubtitle(AppServices services) {
    if (!services.medicineRepository.isReady) {
      return AppStrings.medicineOrganizerFallbackSubtitle;
    }
    final List<Medicine> all = services.medicineRepository.getAll();
    if (all.isEmpty) {
      return AppStrings.medicineOrganizerFallbackSubtitle;
    }
    final Medicine? next = services.medicineRepository.getNextDose();
    if (next == null) {
      return 'All doses handled for today';
    }
    return 'Next: ${next.name} · ${next.formattedEffectiveTime}';
  }

  String _audioSubtitle(AppServices services) {
    if (!services.audioLibraryRepository.isReady) {
      return AppStrings.audioLibraryFallbackSubtitle;
    }
    final AudioBook? recent =
        services.audioLibraryRepository.getRecentlyPlayed();
    if (recent == null) {
      return AppStrings.audioLibraryFallbackSubtitle;
    }
    return 'Resume: ${recent.title}';
  }

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color mutedColor = scheme.onSurfaceVariant;
    final bool isDark = theme.brightness == Brightness.dark;
    final bool highContrast =
        (theme.extension<AppThemeFlags>()?.highContrast ?? false) ||
            MediaQuery.highContrastOf(context);
    final double textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final Color primaryFill = scheme.primaryContainer;
    final Color onPrimaryFill = scheme.onPrimaryContainer;
    final Color readTextFill = highContrast
        ? (isDark ? const Color(0xFF005A63) : const Color(0xFF005058))
        : AppColors.teal;
    final Color interactiveBorder = highContrast
        ? scheme.outline
        : (isDark ? AppColors.darkOutline : scheme.outline);
    final double cardBorderWidth = highContrast ? 2.0 : 1.5;
    final Color focusRingColor = highContrast ? navy : scheme.primary;
    final Color emergencyColor = isDark ? AppColors.darkRed : AppColors.red;
    final Color emergencyBg =
        isDark ? AppColors.darkSoftRed : AppColors.softRed;
    final Color emergencyBadgeFg = isDark ? AppColors.black : AppColors.white;

    final String headerSubtitle = _firstName != null
        ? 'Welcome back, $_firstName'
        : AppStrings.homeSubtitle;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double wideThreshold =
                textScale > 1.3 ? 960 : (textScale > 1.1 ? 720 : 600);
            final bool isWide = constraints.maxWidth >= wideThreshold;
            final double maxWidth = isWide ? 760 : AppDimens.maxContentWidth;

            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: ListenableBuilder(
                  listenable: Listenable.merge([
                    services.audioLibraryRepository,
                    services.medicineRepository,
                  ]),
                  builder: (context, _) {
                    final Widget describeCard = _HeroVisionCard(
                      title: AppStrings.describeScene,
                      subtitle: AppStrings.describeSceneSubtitle,
                      icon: Icons.visibility_outlined,
                      backgroundColor: primaryFill,
                      foregroundColor: onPrimaryFill,
                      surfaceColor: scheme.surface,
                      focusRingColor: navy,
                      darkBorderColor: scheme.outline,
                      isDark: isDark,
                      highContrast: highContrast,
                      onTap: () => _openRoute(AppRoutes.sceneCapture),
                    );

                    final Widget readTextCard = _HeroVisionCard(
                      title: AppStrings.readText,
                      subtitle: AppStrings.readTextSubtitle,
                      icon: Icons.description_outlined,
                      backgroundColor: readTextFill,
                      foregroundColor: AppColors.white,
                      surfaceColor: scheme.surface,
                      focusRingColor: navy,
                      darkBorderColor: scheme.outline,
                      isDark: isDark,
                      highContrast: highContrast,
                      onTap: () => _openRoute(AppRoutes.textCapture),
                    );

                    final Widget docCard = _DailyToolCard(
                      title: AppStrings.documentManager,
                      subtitle: _documentsSubtitle(),
                      icon: Icons.folder_copy_outlined,
                      badgeBg: highContrast
                          ? primaryFill
                          : (isDark
                              ? AppColors.darkElevated
                              : const Color(0xFFE4ECFF)),
                      badgeFg: highContrast
                          ? onPrimaryFill
                          : (isDark ? AppColors.lightBlue : AppColors.blue),
                      cardBg: scheme.surfaceContainer,
                      borderColor: interactiveBorder,
                      focusColor: focusRingColor,
                      borderWidth: cardBorderWidth,
                      titleColor: navy,
                      subtitleColor: mutedColor,
                      onTap: () => _openRoute(AppRoutes.documents),
                    );

                    final Widget medCard = _DailyToolCard(
                      title: AppStrings.medicineOrganizer,
                      subtitle: _medicineSubtitle(services),
                      icon: Icons.medication_outlined,
                      badgeBg: highContrast
                          ? primaryFill
                          : (isDark
                              ? AppColors.darkSoftGreen
                              : AppColors.softGreen),
                      badgeFg: highContrast
                          ? onPrimaryFill
                          : (isDark ? AppColors.darkGreen : AppColors.green),
                      cardBg: scheme.surfaceContainer,
                      borderColor: interactiveBorder,
                      focusColor: focusRingColor,
                      borderWidth: cardBorderWidth,
                      titleColor: navy,
                      subtitleColor: mutedColor,
                      onTap: () => _openRoute(AppRoutes.medicineOrganizer),
                    );

                    final Widget audioCard = _DailyToolCard(
                      title: AppStrings.audioLibrary,
                      subtitle: _audioSubtitle(services),
                      icon: Icons.headphones_outlined,
                      badgeBg: highContrast
                          ? primaryFill
                          : (isDark
                              ? AppColors.darkSoftYellow
                              : AppColors.softYellow),
                      badgeFg: highContrast
                          ? onPrimaryFill
                          : (isDark
                              ? AppColors.yellow
                              : const Color(0xFF8C5A00)),
                      cardBg: scheme.surfaceContainer,
                      borderColor: interactiveBorder,
                      focusColor: focusRingColor,
                      borderWidth: cardBorderWidth,
                      titleColor: navy,
                      subtitleColor: mutedColor,
                      onTap: () => _openRoute(AppRoutes.audioLibrary),
                    );

                    final Widget placesCard = _DailyToolCard(
                      title: AppStrings.placesTitle,
                      subtitle: AppStrings.placesSubtitle,
                      icon: Icons.place_outlined,
                      badgeBg: highContrast
                          ? primaryFill
                          : (isDark
                              ? AppColors.darkElevated
                              : const Color(0xFFE4ECFF)),
                      badgeFg: highContrast
                          ? onPrimaryFill
                          : (isDark ? AppColors.lightBlue : AppColors.blue),
                      cardBg: scheme.surfaceContainer,
                      borderColor: interactiveBorder,
                      focusColor: focusRingColor,
                      borderWidth: cardBorderWidth,
                      titleColor: navy,
                      subtitleColor: mutedColor,
                      onTap: () => _openRoute(AppRoutes.places),
                    );

                    final Widget emergencyCard = _EmergencyCard(
                      title: AppStrings.emergencyAssistance,
                      subtitle: AppStrings.emergencySubtitle,
                      backgroundColor: emergencyBg,
                      accentColor: emergencyColor,
                      badgeFg: emergencyBadgeFg,
                      subtitleColor: navy,
                      surfaceColor: scheme.surface,
                      borderWidth: highContrast ? 2.2 : 1.8,
                      onTap: () => _openRoute(AppRoutes.emergency),
                    );

                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FocusTraversalGroup(
                            child: _HomeHeader(
                              title: AppStrings.sightPath,
                              subtitle: headerSubtitle,
                              badgeColor: primaryFill,
                              badgeForeground: onPrimaryFill,
                              titleColor: navy,
                              subtitleColor: mutedColor,
                              utilityBg: scheme.surfaceContainer,
                              utilityBorder: interactiveBorder,
                              utilityBorderWidth: cardBorderWidth,
                              focusRingColor: focusRingColor,
                              showInlineUtilities: isWide,
                              onHelpTap: () => _openRoute(AppRoutes.help),
                              onLogoutTap: _confirmAndLogout,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FocusTraversalGroup(
                            child: ValueListenableBuilder<TtsPlaybackState>(
                              valueListenable: services.tts.state,
                              builder: (context, ttsState, _) {
                                final bool isPlaying = _speakingWelcome &&
                                    ttsState == TtsPlaybackState.playing;
                                return _VoiceGuideBanner(
                                  isPlaying: isPlaying,
                                  primaryFill: primaryFill,
                                  onPrimaryFill: onPrimaryFill,
                                  activeBorder: scheme.primary,
                                  idleBorder: interactiveBorder,
                                  focusColor: focusRingColor,
                                  borderWidth: isPlaying || highContrast
                                      ? 2.0
                                      : cardBorderWidth,
                                  surfaceColor: scheme.surfaceContainer,
                                  titleColor: navy,
                                  subtitleColor: mutedColor,
                                  onTap: _toggleWelcomeSpeech,
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 18),
                          FocusTraversalGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _SectionLabel(
                                  title: AppStrings.visionToolsSection,
                                  color: mutedColor,
                                ),
                                const SizedBox(height: 8),
                                if (isWide)
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: describeCard),
                                        const SizedBox(width: 12),
                                        Expanded(child: readTextCard),
                                      ],
                                    ),
                                  )
                                else ...[
                                  describeCard,
                                  const SizedBox(height: 12),
                                  readTextCard,
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          FocusTraversalGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _SectionLabel(
                                  title: AppStrings.dailyToolsSection,
                                  color: mutedColor,
                                ),
                                const SizedBox(height: 8),
                                if (isWide) ...[
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: docCard),
                                        const SizedBox(width: 12),
                                        Expanded(child: medCard),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: audioCard),
                                        const SizedBox(width: 12),
                                        Expanded(child: placesCard),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  emergencyCard,
                                ] else ...[
                                  docCard,
                                  const SizedBox(height: 10),
                                  medCard,
                                  const SizedBox(height: 10),
                                  audioCard,
                                  const SizedBox(height: 10),
                                  placesCard,
                                  const SizedBox(height: 14),
                                  emergencyCard,
                                ],
                              ],
                            ),
                          ),
                          if (!isWide) ...[
                            const SizedBox(height: 14),
                            FocusTraversalGroup(
                              child: _UtilityActionButton(
                                label: AppStrings.help,
                                icon: Icons.help_outline_rounded,
                                backgroundColor: scheme.surfaceContainer,
                                borderColor: interactiveBorder,
                                borderWidth: cardBorderWidth,
                                focusColor: focusRingColor,
                                foregroundColor: navy,
                                expandWidth: true,
                                onTap: () => _openRoute(AppRoutes.help),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: interactiveBorder,
                                width: highContrast ? 1.6 : 1.0,
                              ),
                            ),
                            child: const SafetyBanner(
                              message: AppStrings.homeSafetyNotice,
                              outlined: false,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: const AppNavBar(currentTab: AppNavTab.home),
    );
  }
}

class _FocusableSemanticCard extends StatefulWidget {
  const _FocusableSemanticCard({
    required this.semanticLabel,
    required this.backgroundColor,
    required this.borderRadius,
    required this.idleBorder,
    required this.focusBorder,
    required this.onTap,
    required this.child,
    this.onTapHint,
    this.elevation = 0,
    this.shadowColor,
    this.outerFocusRingColor,
  });

  final String semanticLabel;
  final String? onTapHint;
  final Color backgroundColor;
  final BorderRadius borderRadius;
  final BorderSide idleBorder;
  final BorderSide focusBorder;
  final Color? outerFocusRingColor;
  final double elevation;
  final Color? shadowColor;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_FocusableSemanticCard> createState() => _FocusableSemanticCardState();
}

class _FocusableSemanticCardState extends State<_FocusableSemanticCard> {
  final WidgetStatesController _statesController = WidgetStatesController();

  @override
  void dispose() {
    _statesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _statesController,
      builder: (context, states, _) {
        final bool isFocused = states.contains(WidgetState.focused);
        final BorderSide activeSide =
            isFocused ? widget.focusBorder : widget.idleBorder;

        Widget card = Semantics(
          container: true,
          button: true,
          label: widget.semanticLabel,
          onTapHint: widget.onTapHint,
          child: Material(
            color: widget.backgroundColor,
            elevation: widget.elevation,
            shadowColor: widget.shadowColor,
            shape: RoundedRectangleBorder(
              borderRadius: widget.borderRadius,
              side: activeSide,
            ),
            child: InkWell(
              statesController: _statesController,
              onTap: widget.onTap,
              borderRadius: widget.borderRadius,
              child: ExcludeSemantics(child: widget.child),
            ),
          ),
        );

        if (widget.outerFocusRingColor != null) {
          card = DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(23),
              border: isFocused
                  ? Border.all(color: widget.outerFocusRingColor!, width: 2.5)
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: card,
            ),
          );
        }

        return card;
      },
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.title,
    required this.subtitle,
    required this.badgeColor,
    required this.badgeForeground,
    required this.titleColor,
    required this.subtitleColor,
    required this.utilityBg,
    required this.utilityBorder,
    required this.utilityBorderWidth,
    required this.focusRingColor,
    required this.showInlineUtilities,
    required this.onHelpTap,
    required this.onLogoutTap,
  });

  final String title;
  final String subtitle;
  final Color badgeColor;
  final Color badgeForeground;
  final Color titleColor;
  final Color subtitleColor;
  final Color utilityBg;
  final Color utilityBorder;
  final double utilityBorderWidth;
  final Color focusRingColor;
  final bool showInlineUtilities;
  final VoidCallback onHelpTap;
  final VoidCallback onLogoutTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.visibility_outlined,
              color: badgeForeground,
              size: 26,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    letterSpacing: -0.3,
                    color: titleColor,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (showInlineUtilities) ...[
          _UtilityActionButton(
            label: AppStrings.help,
            icon: Icons.help_outline_rounded,
            backgroundColor: utilityBg,
            borderColor: utilityBorder,
            borderWidth: utilityBorderWidth,
            focusColor: focusRingColor,
            foregroundColor: titleColor,
            expandWidth: false,
            onTap: onHelpTap,
          ),
          const SizedBox(width: 8),
        ],
        IconButton(
          tooltip: AppStrings.logout,
          onPressed: onLogoutTap,
          constraints: const BoxConstraints.tightFor(width: 56, height: 56),
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll<Color>(utilityBg),
            foregroundColor: WidgetStatePropertyAll<Color>(titleColor),
            shape: WidgetStatePropertyAll<OutlinedBorder>(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
              if (states.contains(WidgetState.focused)) {
                return BorderSide(color: focusRingColor, width: 3);
              }
              return BorderSide(
                color: utilityBorder,
                width: utilityBorderWidth,
              );
            }),
          ),
          icon: const Icon(Icons.logout_rounded, size: 24),
        ),
      ],
    );
  }
}

class _VoiceGuideBanner extends StatelessWidget {
  const _VoiceGuideBanner({
    required this.isPlaying,
    required this.primaryFill,
    required this.onPrimaryFill,
    required this.activeBorder,
    required this.idleBorder,
    required this.focusColor,
    required this.borderWidth,
    required this.surfaceColor,
    required this.titleColor,
    required this.subtitleColor,
    required this.onTap,
  });

  final bool isPlaying;
  final Color primaryFill;
  final Color onPrimaryFill;
  final Color activeBorder;
  final Color idleBorder;
  final Color focusColor;
  final double borderWidth;
  final Color surfaceColor;
  final Color titleColor;
  final Color subtitleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String heading =
        isPlaying ? AppStrings.speakingGuidePrompt : AppStrings.readyPrompt;
    final String subline =
        isPlaying ? AppStrings.tapToStopAudio : AppStrings.hearWelcomeAgain;
    final String pillText =
        isPlaying ? AppStrings.stopLabel : AppStrings.listenLabel;
    final double textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final Widget pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: primaryFill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
            color: onPrimaryFill,
            size: 18,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              pillText,
              style: TextStyle(
                color: onPrimaryFill,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    return _FocusableSemanticCard(
      semanticLabel: '$heading $subline. $pillText',
      onTapHint: isPlaying ? AppStrings.tapToStopAudio : AppStrings.listenLabel,
      backgroundColor: surfaceColor,
      borderRadius: BorderRadius.circular(16),
      idleBorder: BorderSide(
        color: isPlaying ? activeBorder : idleBorder,
        width: borderWidth,
      ),
      focusBorder: BorderSide(color: focusColor, width: 3.0),
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool stackPill =
              textScale >= 1.35 || constraints.maxWidth < 300;
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                crossAxisAlignment: stackPill
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: primaryFill,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      isPlaying
                          ? Icons.graphic_eq_rounded
                          : Icons.volume_up_rounded,
                      color: onPrimaryFill,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          heading,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subline,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: subtitleColor,
                            height: 1.25,
                          ),
                        ),
                        if (stackPill) ...[
                          const SizedBox(height: 10),
                          pill,
                        ],
                      ],
                    ),
                  ),
                  if (!stackPill) ...[
                    const SizedBox(width: 10),
                    pill,
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.title,
    required this.color,
  });

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(left: 2),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _HeroVisionCard extends StatelessWidget {
  const _HeroVisionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.surfaceColor,
    required this.focusRingColor,
    required this.darkBorderColor,
    required this.isDark,
    required this.highContrast,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color surfaceColor;
  final Color focusRingColor;
  final Color darkBorderColor;
  final bool isDark;
  final bool highContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final BorderSide cardSide = highContrast
        ? BorderSide(color: focusRingColor, width: 2.0)
        : (isDark
            ? BorderSide(color: darkBorderColor, width: 1.5)
            : BorderSide.none);

    return _FocusableSemanticCard(
      semanticLabel: '$title. $subtitle',
      backgroundColor: backgroundColor,
      elevation: (isDark || highContrast) ? 0 : 2,
      shadowColor: AppColors.navy.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(20),
      idleBorder: cardSide,
      focusBorder: BorderSide(color: surfaceColor, width: 2.5),
      outerFocusRingColor: focusRingColor,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 88),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: foregroundColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: foregroundColor.withValues(alpha: 0.24),
                    width: 1,
                  ),
                ),
                child: Icon(icon, color: foregroundColor, size: 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foregroundColor,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: highContrast
                            ? foregroundColor
                            : foregroundColor.withValues(alpha: 0.94),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: foregroundColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: foregroundColor,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyToolCard extends StatelessWidget {
  const _DailyToolCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeBg,
    required this.badgeFg,
    required this.cardBg,
    required this.borderColor,
    required this.focusColor,
    required this.borderWidth,
    required this.titleColor,
    required this.subtitleColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color badgeBg;
  final Color badgeFg;
  final Color cardBg;
  final Color borderColor;
  final Color focusColor;
  final double borderWidth;
  final Color titleColor;
  final Color subtitleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _FocusableSemanticCard(
      semanticLabel: '$title. $subtitle',
      backgroundColor: cardBg,
      borderRadius: BorderRadius.circular(16),
      idleBorder: BorderSide(color: borderColor, width: borderWidth),
      focusBorder: BorderSide(color: focusColor, width: 3.0),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 70),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: badgeFg, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: subtitleColor,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: subtitleColor,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmergencyCard extends StatelessWidget {
  const _EmergencyCard({
    required this.title,
    required this.subtitle,
    required this.backgroundColor,
    required this.accentColor,
    required this.badgeFg,
    required this.subtitleColor,
    required this.surfaceColor,
    required this.borderWidth,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Color backgroundColor;
  final Color accentColor;
  final Color badgeFg;
  final Color subtitleColor;
  final Color surfaceColor;
  final double borderWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _FocusableSemanticCard(
      semanticLabel: '$title. $subtitle',
      backgroundColor: backgroundColor,
      borderRadius: BorderRadius.circular(16),
      idleBorder: BorderSide(color: accentColor, width: borderWidth),
      focusBorder: BorderSide(color: surfaceColor, width: 2.5),
      outerFocusRingColor: subtitleColor,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 70),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.sos_rounded,
                  color: badgeFg,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: subtitleColor,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward_rounded,
                color: accentColor,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UtilityActionButton extends StatelessWidget {
  const _UtilityActionButton({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.focusColor,
    required this.foregroundColor,
    required this.expandWidth,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final Color focusColor;
  final Color foregroundColor;
  final bool expandWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(backgroundColor),
        foregroundColor: WidgetStatePropertyAll<Color>(foregroundColor),
        minimumSize: WidgetStatePropertyAll<Size>(
          expandWidth ? const Size.fromHeight(56) : const Size(56, 56),
        ),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: focusColor, width: 3.0);
          }
          return BorderSide(color: borderColor, width: borderWidth);
        }),
      ),
      child: Row(
        mainAxisSize: expandWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: foregroundColor),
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
