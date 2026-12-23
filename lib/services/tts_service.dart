import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:settings_screen/main.dart' show AppSettings;

enum TtsPlaybackState { idle, playing, paused, stopped }

typedef TtsHapticFeedback = Future<void> Function();

class TtsService {
  TtsService({
    AppSettings? settings,
    FlutterTts? tts,
    TtsHapticFeedback? hapticFeedback,
  })  : _settings = settings,
        _tts = tts ?? FlutterTts(),
        _hapticFeedback = hapticFeedback ?? HapticFeedback.lightImpact {
    _configureHandlers();
  }

  final FlutterTts _tts;
  final TtsHapticFeedback _hapticFeedback;
  AppSettings? _settings;

  final ValueNotifier<TtsPlaybackState> state =
      ValueNotifier<TtsPlaybackState>(TtsPlaybackState.idle);
  final ValueNotifier<int> currentLineIndex = ValueNotifier<int>(-1);

  List<String> _lines = const [];
  int _resumeIndex = 0;
  int _playbackEpoch = 0;

  void attachSettings(AppSettings? settings) {
    _settings = settings;
  }

  void _configureHandlers() {
    try {
      _tts.setErrorHandler((_) {
        state.value = TtsPlaybackState.stopped;
      });
    } catch (_) {
      // Ignore in unit/widget test environments without platform channels.
    }
  }

  Future<bool> _isLanguageAvailable(String locale) async {
    try {
      final dynamic result = await _tts.isLanguageAvailable(locale);
      if (result is bool) return result;
      if (result is num) return result != 0;
    } catch (_) {
      // Assume available when platform channel does not implement checks.
    }
    return true;
  }

  Future<void> _applySettings() async {
    final AppSettings? settings = _settings;
    final bool isAr = settings?.lang == 'ar';
    final int rateIndex = (settings?.rate ?? 2).clamp(0, 4);
    final double rate = AppSettings.ttsRates[rateIndex];
    String locale = isAr ? 'ar-EG' : 'en-US';
    if (isAr && !await _isLanguageAvailable(locale)) {
      locale = await _isLanguageAvailable('ar') ? 'ar' : 'en-US';
    }
    try {
      await _tts.setLanguage(locale);
      await _tts.setSpeechRate(rate);
      await _tts.awaitSpeakCompletion(true);
    } catch (_) {
      // Safe fallback when TTS plugin channel is unavailable.
    }
  }

  Future<void> speak(String text) async {
    final List<String> lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    await speakLines(lines);
  }

  Future<void> speakLines(List<String> lines, {int startIndex = 0}) async {
    final List<String> cleaned =
        lines.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (cleaned.isEmpty) return;

    _playbackEpoch++;
    final int epoch = _playbackEpoch;
    _lines = cleaned;
    _resumeIndex = startIndex.clamp(0, cleaned.length - 1);

    try {
      await _tts.stop();
    } catch (_) {}

    if (_settings?.vibe ?? false) {
      unawaited(_hapticFeedback());
    }

    await _applySettings();
    if (epoch != _playbackEpoch) return;

    state.value = TtsPlaybackState.playing;
    await _speakFromIndex(epoch, _resumeIndex);
  }

  Future<void> _speakFromIndex(int epoch, int start) async {
    for (int i = start; i < _lines.length; i++) {
      if (epoch != _playbackEpoch || state.value != TtsPlaybackState.playing) {
        return;
      }
      _resumeIndex = i;
      currentLineIndex.value = i;
      try {
        await _tts.speak(_lines[i]);
      } catch (_) {
        if (epoch == _playbackEpoch) {
          state.value = TtsPlaybackState.stopped;
          currentLineIndex.value = -1;
        }
        return;
      }
      if (epoch != _playbackEpoch || state.value != TtsPlaybackState.playing) {
        return;
      }
    }
    if (epoch == _playbackEpoch) {
      state.value = TtsPlaybackState.idle;
      currentLineIndex.value = -1;
      _resumeIndex = 0;
    }
  }

  Future<void> pause() async {
    if (state.value != TtsPlaybackState.playing) return;
    _playbackEpoch++;
    state.value = TtsPlaybackState.paused;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> resume() async {
    if (state.value != TtsPlaybackState.paused || _lines.isEmpty) return;
    await speakLines(_lines, startIndex: _resumeIndex);
  }

  Future<void> replay() async {
    if (_lines.isEmpty) return;
    await speakLines(_lines, startIndex: 0);
  }

  Future<void> stop() async {
    _playbackEpoch++;
    _resumeIndex = 0;
    currentLineIndex.value = -1;
    state.value = TtsPlaybackState.stopped;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  void dispose() {
    _playbackEpoch++;
    state.dispose();
    currentLineIndex.dispose();
  }
}
