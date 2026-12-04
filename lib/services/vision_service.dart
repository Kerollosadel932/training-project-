import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../data/models/scene_description_result.dart';

abstract class VisionService {
  bool get isConfigured;
  Future<SceneDescriptionResult> describeScene(
    Uint8List imageBytes, {
    String languageCode = 'en',
  });
}

/// Configurable AI vision client using compile-time `--dart-define` settings:
/// - `VISION_API_URL` (OpenAI-compatible chat completions endpoint)
/// - `VISION_API_KEY` (API key/token; never hardcoded in client source)
/// - `VISION_MODEL` (optional, defaults to `gpt-4o-mini`)
class ConfigurableVisionService implements VisionService {
  ConfigurableVisionService({
    http.Client? client,
    String? apiUrl,
    String? apiKey,
    String? model,
  })  : _client = client ?? http.Client(),
        _apiUrl = apiUrl ??
            const String.fromEnvironment(
              'VISION_API_URL',
              defaultValue: 'https://api.openai.com/v1/chat/completions',
            ),
        _apiKey =
            apiKey ?? const String.fromEnvironment('VISION_API_KEY', defaultValue: ''),
        _model = model ??
            const String.fromEnvironment('VISION_MODEL', defaultValue: 'gpt-4o-mini');

  final http.Client _client;
  final String _apiUrl;
  final String _apiKey;
  final String _model;

  @override
  bool get isConfigured => _apiKey.trim().isNotEmpty && _apiUrl.trim().isNotEmpty;

  @override
  Future<SceneDescriptionResult> describeScene(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) async {
    if (!isConfigured) {
      return const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: false,
        errorMessage:
            'No AI vision service is configured. Run the app with '
            '--dart-define=VISION_API_KEY=your_key (and optional VISION_API_URL / VISION_MODEL) '
            'to enable live scene descriptions.',
      );
    }

    try {
      final String base64Image = base64Encode(imageBytes);
      final String langLabel = languageCode == 'ar' ? 'Arabic' : 'English';
      final http.Response response = await _client
          .post(
            Uri.parse(_apiUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_apiKey',
            },
            body: jsonEncode({
              'model': _model,
              'response_format': {'type': 'json_object'},
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'text',
                      'text':
                          'Describe this scene concisely in $langLabel for a blind or low-vision user. '
                              'Return JSON with keys "description" (string) and "items" (array of up to 6 short object names).',
                    },
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url': 'data:image/jpeg;base64,$base64Image',
                      },
                    },
                  ],
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return SceneDescriptionResult(
          description: '',
          detectedItems: const [],
          isConfigured: true,
          errorMessage:
              'Vision service returned HTTP ${response.statusCode}. Please check your endpoint and credentials.',
        );
      }

      final Map<String, dynamic> decoded =
          jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic> choices = decoded['choices'] as List<dynamic>? ?? [];
      if (choices.isEmpty) {
        return const SceneDescriptionResult(
          description: '',
          detectedItems: [],
          isConfigured: true,
          errorMessage: 'The vision service returned an empty response.',
        );
      }

      final Map<String, dynamic> message =
          (choices.first as Map<String, dynamic>)['message']
              as Map<String, dynamic>;
      final String content = (message['content'] as String? ?? '').trim();
      return _parseModelOutput(content);
    } catch (e) {
      return SceneDescriptionResult(
        description: '',
        detectedItems: const [],
        isConfigured: true,
        errorMessage: 'Could not describe scene: $e',
      );
    }
  }

  SceneDescriptionResult _parseModelOutput(String raw) {
    if (raw.isEmpty) {
      return const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: true,
        errorMessage: 'No description was returned.',
      );
    }
    try {
      final Map<String, dynamic> parsed =
          jsonDecode(raw) as Map<String, dynamic>;
      final String description =
          (parsed['description'] as String? ?? '').trim();
      final List<String> items = (parsed['items'] as List<dynamic>? ?? [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      return SceneDescriptionResult(
        description: description,
        detectedItems: items,
        isConfigured: true,
      );
    } catch (_) {
      return SceneDescriptionResult(
        description: raw,
        detectedItems: const [],
        isConfigured: true,
      );
    }
  }
}
