import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../services/tts_service.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/pill_back_button.dart';

class _HelpTopic {
  const _HelpTopic({
    required this.title,
    required this.lines,
  });

  final String title;
  final List<String> lines;
}

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  static const List<_HelpTopic> _topics = [
    _HelpTopic(
      title: 'Getting started',
      lines: [
        '1. Choose Describe Scene or Read Text from the SightPath home screen.',
        '2. Allow camera permission when prompted so the app can capture photos.',
        '3. Use Settings anytime to adjust speech rate, language, text size, Auto-read results, high contrast, or vibration.',
      ],
    ),
    _HelpTopic(
      title: 'Describe a scene',
      lines: [
        '1. Open Describe Scene.',
        '2. Point the phone forward.',
        '3. Tap Capture and listen.',
        '4. Use Replay, Stop, Describe Again, or Home on the results screen.',
      ],
    ),
    _HelpTopic(
      title: 'Read text',
      lines: [
        '1. Open Read Text.',
        '2. Hold steady above the printed English page.',
        '3. Tap Capture Text (English OCR only).',
        '4. Use Play, Pause, Resume, Stop, Replay from start, or Read Another.',
      ],
    ),
    _HelpTopic(
      title: 'Tips for good photos',
      lines: [
        '1. Use bright, even lighting when possible.',
        '2. Keep the camera lens clean and hold steady for one second before tapping Capture.',
        '3. Turn on Flash in dim rooms if your device supports it.',
      ],
    ),
    _HelpTopic(
      title: 'Screen reader and settings tips',
      lines: [
        '1. All primary actions have clear accessibility labels for TalkBack and VoiceOver.',
        '2. Open Settings to adjust 5 speech-rate levels, test voice, Auto-read results, text size, high contrast, dark mode, or vibration.',
        '3. Use Reset to Defaults in Settings if you want to restore all default options.',
      ],
    ),
    _HelpTopic(
      title: 'Common errors',
      lines: [
        '1. Camera permission denied: tap Open Settings to enable camera access, or choose an image from your device.',
        '2. No text found: hold the camera steadier above clear printed English text in brighter light and try again.',
        '3. Analysis failed: check your internet connection and tap Try Again or return Home.',
      ],
    ),
    _HelpTopic(
      title: 'Limits and safety',
      lines: [
        '1. Descriptions and recognized results may be incomplete or incorrect. Do not use this application for safety decisions or navigation.',
        '2. SightPath does not replace a white cane or guide dog.',
      ],
    ),
  ];

  int _expandedIndex = 1; // Matches Canva screenshot: "Describe a scene" open
  int? _playingSectionIndex;
  int _playbackRequest = 0;

  Future<void> _playFullGuide() async {
    final TtsService tts = AppScope.of(context).tts;
    if (tts.state.value == TtsPlaybackState.playing &&
        _playingSectionIndex == -1) {
      final int request = ++_playbackRequest;
      await tts.stop();
      if (mounted && request == _playbackRequest) {
        setState(() => _playingSectionIndex = null);
      }
      return;
    }
    final int request = ++_playbackRequest;
    setState(() => _playingSectionIndex = -1);
    final List<String> allLines = [
      for (final topic in _topics) ...[topic.title, ...topic.lines],
    ];
    try {
      await tts.speakLines(allLines);
    } catch (_) {
      // Keep the Help screen usable if a platform TTS implementation fails.
    } finally {
      if (mounted && request == _playbackRequest) {
        setState(() => _playingSectionIndex = null);
      }
    }
  }

  Future<void> _playSection(int index) async {
    final TtsService tts = AppScope.of(context).tts;
    if (tts.state.value == TtsPlaybackState.playing &&
        _playingSectionIndex == index) {
      final int request = ++_playbackRequest;
      await tts.stop();
      if (mounted && request == _playbackRequest) {
        setState(() => _playingSectionIndex = null);
      }
      return;
    }
    final int request = ++_playbackRequest;
    setState(() => _playingSectionIndex = index);
    try {
      await tts.speakLines([_topics[index].title, ..._topics[index].lines]);
    } catch (_) {
      // Keep the Help screen usable if a platform TTS implementation fails.
    } finally {
      if (mounted && request == _playbackRequest) {
        setState(() => _playingSectionIndex = null);
      }
    }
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

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _playingSectionIndex != null) {
          unawaited(AppScope.maybeOf(context)?.tts.stop());
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PillBackButton(
                        onPressed: () async {
                          if (_playingSectionIndex != null) {
                            _playbackRequest++;
                            await AppScope.of(context).tts.stop();
                          }
                          if (context.mounted) Navigator.maybePop(context);
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(
                        AppStrings.help,
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: _playFullGuide,
                      icon: Icon(
                        _playingSectionIndex == -1
                            ? Icons.stop
                            : Icons.volume_up,
                        color: onPrimary,
                      ),
                      label: Text(
                        _playingSectionIndex == -1
                            ? 'Stop full guide'
                            : 'Listen to full guide',
                        style: TextStyle(
                          color: onPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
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
                    const SizedBox(height: 14),
                    ...List.generate(_topics.length, (index) {
                      final _HelpTopic topic = _topics[index];
                      final bool expanded = _expandedIndex == index;
                      final bool playingThis = _playingSectionIndex == index;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: expanded ? primary : scheme.outlineVariant,
                            width: expanded ? 1.8 : 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(() {
                                _expandedIndex = expanded ? -1 : index;
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 15,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Semantics(
                                        header: true,
                                        child: Text(
                                          topic.title,
                                          style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: navy,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      expanded
                                          ? Icons.keyboard_arrow_up
                                          : Icons.keyboard_arrow_down,
                                      color: primary,
                                      size: 26,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (expanded)
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ...topic.lines.map(
                                      (line) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 6),
                                        child: Text(
                                          line,
                                          style: TextStyle(
                                            fontSize: 15,
                                            color: navy,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      onPressed: () => _playSection(index),
                                      icon: Icon(
                                        playingThis
                                            ? Icons.stop
                                            : Icons.volume_up,
                                        color: primary,
                                      ),
                                      label: Text(
                                        playingThis
                                            ? 'Stop'
                                            : 'Play this section',
                                        style: TextStyle(
                                          color: navy,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(56, 56),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                        ),
                                        shape: const StadiumBorder(),
                                        side: BorderSide(
                                          color: primary,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: const AppNavBar(),
      ),
    );
  }
}
