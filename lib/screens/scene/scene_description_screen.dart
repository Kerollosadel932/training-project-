import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/scene_description_result.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/pill_back_button.dart';
import '../../widgets/safety_banner.dart';

class SceneDescriptionScreen extends StatefulWidget {
  const SceneDescriptionScreen({super.key, this.imageBytes});

  final Uint8List? imageBytes;

  @override
  State<SceneDescriptionScreen> createState() => _SceneDescriptionScreenState();
}

class _SceneDescriptionScreenState extends State<SceneDescriptionScreen> {
  SceneDescriptionResult? _result;
  bool _loading = true;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _analyzeScene();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _analyzeScene() async {
    final Uint8List? bytes = widget.imageBytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() {
        _loading = false;
        _result = const SceneDescriptionResult(
          description: '',
          detectedItems: [],
          isConfigured: false,
          errorMessage: 'No photo was provided. Capture a photo first.',
        );
      });
      return;
    }

    setState(() => _loading = true);
    final AppServices services = AppScope.of(context);
    final bool autoRead = services.settings?.autoRead ?? true;
    final String lang = services.settings?.lang ?? 'en';
    if (autoRead) {
      unawaited(services.tts.speak('Analyzing.').catchError((_) {}));
    }
    SceneDescriptionResult res;
    try {
      res = await services.vision.describeScene(bytes, languageCode: lang);
    } catch (_) {
      res = SceneDescriptionResult(
        description: '',
        detectedItems: const [],
        isConfigured: services.vision.isConfigured,
        errorMessage:
            'Could not describe this scene. Check your connection and try again.',
      );
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _result = res;
    });
    if (res.hasContent) {
      if (autoRead) {
        try {
          await services.tts.speak(res.description);
        } catch (_) {
          // Keep the description on screen if the speech plugin is unavailable.
        }
      }
    } else {
      unawaited(
        services.tts.speak('Analysis failed.').catchError((_) {}),
      );
    }
  }

  Future<void> _replay() async {
    final String text = _result?.description ?? '';
    if (text.isEmpty) return;
    await AppScope.of(context).tts.speak(text);
  }

  Future<void> _stop() async {
    await AppScope.of(context).tts.stop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Uint8List? bytes = widget.imageBytes;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PillBackButton(
                      onPressed: () async {
                        await _stop();
                        if (context.mounted) Navigator.maybePop(context);
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      AppStrings.sceneDescription,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 120,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.cameraBg,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: bytes != null && bytes.isNotEmpty
                        ? Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Text(
                                'Captured photo',
                                style: TextStyle(color: AppColors.white),
                              ),
                            ),
                          )
                        : const Center(
                            child: Text(
                              'No captured photo',
                              style: TextStyle(color: AppColors.white),
                            ),
                          ),
                  ),
                  const SizedBox(height: 14),
                  _buildDescriptionCard(navy, cardBg, scheme.outlineVariant),
                  const SizedBox(height: 14),
                  if (_result != null && _result!.detectedItems.isNotEmpty) ...[
                    Text(
                      AppStrings.detectedItems,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: _result!.detectedItems
                          .map(
                            (item) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: primary, width: 1.5),
                              ),
                              child: Text(
                                item,
                                style: TextStyle(
                                  color: navy,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 14),
                  ],
                  const SafetyBanner(message: AppStrings.sceneSafetyNotice),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed:
                              (_result?.hasContent ?? false) ? _replay : null,
                          icon: Icon(Icons.replay, color: onPrimary),
                          label: Text(
                            AppStrings.replay,
                            style: TextStyle(
                              color: onPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: onPrimary,
                            minimumSize: const Size.fromHeight(72),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _stop,
                          icon: Icon(Icons.stop, color: primary),
                          label: Text(
                            AppStrings.stop,
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: scheme.surface,
                            minimumSize: const Size.fromHeight(72),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            side: BorderSide(color: primary, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await _stop();
                            if (!context.mounted) return;
                            Navigator.pushReplacementNamed(
                              context,
                              AppRoutes.sceneCapture,
                            );
                          },
                          icon: Icon(Icons.refresh, color: primary),
                          label: Text(
                            AppStrings.describeAgain,
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: scheme.surface,
                            minimumSize: const Size.fromHeight(56),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            side: BorderSide(color: primary, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await _stop();
                            if (!context.mounted) return;
                            Navigator.popUntil(
                              context,
                              (Route<dynamic> route) =>
                                  route.settings.name == AppRoutes.home ||
                                  route.isFirst,
                            );
                          },
                          icon: Icon(Icons.home, color: primary),
                          label: Text(
                            AppStrings.home,
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: scheme.surface,
                            minimumSize: const Size.fromHeight(56),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            side: BorderSide(color: primary, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: AppNavBar(
        currentTab: AppNavTab.describeScene,
        activeTabHint: 'Capture a new scene',
        onActiveTabTap: () {
          unawaited(_stop());
          Navigator.pushReplacementNamed(context, AppRoutes.sceneCapture);
        },
      ),
    );
  }

  Widget _buildDescriptionCard(
    Color navy,
    Color cardBg,
    Color borderColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.whatCameraSees,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: navy,
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            Semantics(
              liveRegion: true,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(width: 14),
                    Expanded(child: Text('Analyzing captured scene...')),
                  ],
                ),
              ),
            )
          else if (_result == null || !_result!.hasContent)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _result?.errorMessage ??
                        'Analysis failed. No scene description is available for this photo.',
                    style: TextStyle(
                      fontSize: 16,
                      color: navy,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _analyzeScene,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Try Again'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(56, 56),
                      ),
                    ),
                  ],
                ),
              ],
            )
          else
            Semantics(
              liveRegion: true,
              child: Text(
                _result!.description,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: navy,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
