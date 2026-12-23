import 'package:flutter_tts/flutter_tts.dart';

import 'package:guidepath/services/tts_service.dart';

/// A no-audio test double for screens that depend on TTS playback state.
class FakeTtsService extends TtsService {
  FakeTtsService({super.settings}) : super(tts: FlutterTts());

  @override
  Future<void> speakLines(List<String> lines, {int startIndex = 0}) async {
    if (lines.isEmpty) return;
    state.value = TtsPlaybackState.playing;
    currentLineIndex.value = startIndex.clamp(0, lines.length - 1);
    currentLineIndex.value = lines.length - 1;
    state.value = TtsPlaybackState.idle;
    currentLineIndex.value = -1;
  }

  @override
  Future<void> pause() async {
    if (state.value == TtsPlaybackState.playing) {
      state.value = TtsPlaybackState.paused;
    }
  }

  @override
  Future<void> resume() async {
    if (state.value == TtsPlaybackState.paused) {
      state.value = TtsPlaybackState.playing;
      state.value = TtsPlaybackState.idle;
      currentLineIndex.value = -1;
    }
  }

  @override
  Future<void> stop() async {
    state.value = TtsPlaybackState.stopped;
    currentLineIndex.value = -1;
  }
}
