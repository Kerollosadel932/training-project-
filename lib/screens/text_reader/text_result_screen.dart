import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/ocr_result.dart';
import '../../services/tts_service.dart';
import '../../widgets/pill_back_button.dart';

class TextResultScreen extends StatefulWidget {
  const TextResultScreen({super.key, this.imageBytes});

  final Uint8List? imageBytes;

  @override
  State<TextResultScreen> createState() => _TextResultScreenState();
}

class _TextResultScreenState extends State<TextResultScreen> {
  final ScrollController _scrollController = ScrollController();

  OcrResult? _ocrResult;
  bool _loading = true;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _runOcr();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _runOcr() async {
    final Uint8List? bytes = widget.imageBytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() {
        _loading = false;
        _ocrResult = const OcrResult(
          lines: [],
          isSupported: false,
          errorMessage: 'No image was provided. Capture a page of text first.',
        );
      });
      return;
    }

    setState(() => _loading = true);
    final AppServices services = AppScope.of(context);
    final bool autoRead = services.settings?.autoRead ?? true;
    // OCR is strictly English-only regardless of the TTS speech language setting.
    const String ocrLanguage = 'en';
    OcrResult res;
    try {
      res = await services.ocr.recognizeText(bytes, languageCode: ocrLanguage);
    } catch (_) {
      res = const OcrResult(
        lines: [],
        isSupported: true,
        errorMessage: 'Text recognition failed. Please try again.',
        isRetryable: true,
      );
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _ocrResult = res;
    });
    if (res.hasText) {
      if (autoRead) {
        try {
          await services.tts.speakLines(res.lines);
        } catch (_) {
          // Keep the recognized text visible even if the speech plugin fails.
        }
      }
    } else if (res.errorMessage != null) {
      unawaited(services.tts.speak('Analysis failed.').catchError((_) {}));
    } else {
      unawaited(services.tts.speak('No text found.').catchError((_) {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final TtsService tts = services.tts;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PillBackButton(
                      onPressed: () async {
                        await tts.stop();
                        if (context.mounted) Navigator.maybePop(context);
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      AppStrings.readText,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<TtsPlaybackState>(
                    valueListenable: tts.state,
                    builder: (context, playbackState, _) =>
                        _buildStatusBanner(playbackState, scheme, isDark),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _buildTextPanel(tts, navy, cardBg, scheme, isDark),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.info_outline,
                          size: 18, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Text(
                        AppStrings.recognitionWarning,
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<TtsPlaybackState>(
                    valueListenable: tts.state,
                    builder: (context, playbackState, _) {
                      final bool hasText = _ocrResult?.hasText ?? false;
                      final bool isPlaying =
                          playbackState == TtsPlaybackState.playing;
                      final bool isPaused =
                          playbackState == TtsPlaybackState.paused;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: !hasText
                                      ? null
                                      : (isPlaying
                                          ? tts.pause
                                          : (isPaused
                                              ? tts.resume
                                              : () => tts.speakLines(
                                                  _ocrResult!.lines))),
                                  icon: Icon(
                                    isPlaying ? Icons.pause : Icons.play_arrow,
                                    color: onPrimary,
                                  ),
                                  label: Text(
                                    isPlaying
                                        ? AppStrings.pause
                                        : (isPaused
                                            ? AppStrings.resume
                                            : AppStrings.play),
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
                                  onPressed: hasText ? tts.stop : null,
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
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    side:
                                        BorderSide(color: primary, width: 1.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: hasText
                                ? () => tts.speakLines(_ocrResult!.lines)
                                : null,
                            icon: Icon(Icons.refresh, color: primary),
                            label: Text(
                              AppStrings.replayFromStart,
                              style: TextStyle(
                                color: navy,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: scheme.surface,
                              minimumSize: const Size.fromHeight(56),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              side: BorderSide(color: primary, width: 1.5),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () async {
                                    await tts.stop();
                                    if (!context.mounted) return;
                                    Navigator.pushReplacementNamed(
                                      context,
                                      AppRoutes.textCapture,
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: scheme.surface,
                                    minimumSize: const Size.fromHeight(56),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    side:
                                        BorderSide(color: primary, width: 1.5),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      AppStrings.readAnother,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: TextStyle(
                                        color: navy,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await tts.stop();
                                    if (!context.mounted) return;
                                    Navigator.popUntil(
                                      context,
                                      (Route<dynamic> route) =>
                                          route.settings.name ==
                                              AppRoutes.home ||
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
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    side:
                                        BorderSide(color: primary, width: 1.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner(
    TtsPlaybackState playbackState,
    ColorScheme scheme,
    bool isDark,
  ) {
    final bool hasError = !_loading &&
        (_ocrResult?.errorMessage != null || !(_ocrResult?.hasText ?? false));
    final Color green = isDark ? AppColors.darkGreen : AppColors.green;
    final Color bg = hasError
        ? (isDark ? AppColors.darkSoftYellow : AppColors.softYellow)
        : (isDark ? AppColors.darkSoftGreen : AppColors.softGreen);
    final Color border = hasError ? AppColors.yellow : green;
    final Color textCol = hasError ? scheme.onSurface : green;

    final String statusText;
    if (_loading) {
      statusText = 'Analyzing...';
    } else if (_ocrResult?.errorMessage != null) {
      statusText = 'Analysis failed';
    } else if (!(_ocrResult?.hasText ?? false)) {
      statusText = 'No text found';
    } else {
      statusText = 'Text recognized';
    }

    final String speechLabel = switch (playbackState) {
      TtsPlaybackState.playing => 'Playing',
      TtsPlaybackState.paused => 'Paused',
      TtsPlaybackState.stopped => 'Stopped',
      TtsPlaybackState.idle => 'Ready',
    };

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(
              hasError ? Icons.warning_amber_rounded : Icons.check_circle,
              color: textCol,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                statusText,
                style: TextStyle(
                  color: textCol,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            Icon(Icons.volume_up, color: textCol, size: 20),
            const SizedBox(width: 4),
            Text(
              speechLabel,
              style: TextStyle(
                color: textCol,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextPanel(
    TtsService tts,
    Color navy,
    Color cardBg,
    ColorScheme scheme,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
      ),
      child: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Running text recognition...'),
                ],
              ),
            )
          : !(_ocrResult?.hasText ?? false)
              ? SingleChildScrollView(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _ocrResult?.errorMessage ??
                              'No readable text was found in this image. Try holding steady in brighter light.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: navy,
                            height: 1.4,
                          ),
                        ),
                        if (_ocrResult?.isRetryable ?? false) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _loading ? null : _runOcr,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try Again'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(56, 56),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ValueListenableBuilder<int>(
                  valueListenable: tts.currentLineIndex,
                  builder: (context, activeIndex, _) {
                    final List<String> lines = _ocrResult!.lines;
                    return Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      child: ListView.separated(
                        controller: _scrollController,
                        itemCount: lines.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final bool active = index == activeIndex;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: active
                                ? BoxDecoration(
                                    color: isDark
                                        ? AppColors.darkHighlightYellow
                                        : AppColors.highlightYellow,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: AppColors.yellow,
                                      width: 1,
                                    ),
                                  )
                                : null,
                            child: Text(
                              lines[index],
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight:
                                    active ? FontWeight.w800 : FontWeight.w500,
                                color: navy,
                                height: 1.4,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
