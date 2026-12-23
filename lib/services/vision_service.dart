import 'dart:async';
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

/// Configurable vision client for an endpoint that is safe to call from a
/// public client. Private credentials must be held by a trusted service, never
/// passed through `--dart-define` or embedded in the app bundle.
class ConfigurableVisionService implements VisionService {
  ConfigurableVisionService({
    http.Client? client,
    String? apiUrl,
    String? model,
    this.tokenProvider,
    Duration? timeout,
  })  : _timeout = timeout ?? const Duration(seconds: 30),
        _client = client ?? http.Client(),
        _apiUrl = apiUrl ??
            const String.fromEnvironment(
              'VISION_API_URL',
              defaultValue: '',
            ),
        _model = model ??
            const String.fromEnvironment('VISION_MODEL',
                defaultValue: 'gpt-4o-mini');

  /// Optional supplier of the signed-in user's Firebase ID token. The token is
  /// sent as a Bearer credential so the trusted endpoint can reject anonymous
  /// callers. It identifies the user; it is not a provider API key.
  final Future<String?> Function()? tokenProvider;
  final Duration _timeout;
  final http.Client _client;
  final String _apiUrl;
  final String _model;

  static const Set<String> _credentialQueryKeys = {
    'key',
    'api_key',
    'apikey',
    'token',
    'access_token',
    'authorization',
    'secret',
    'client_secret',
  };

  String? get _configurationError {
    final String configuredUrl = _apiUrl.trim();
    if (configuredUrl.isEmpty) {
      return 'Scene Description is not configured. Set VISION_API_URL to a trusted HTTPS endpoint that accepts the Scene Description request. Do not put provider API keys or private credentials in the Flutter app.';
    }

    final Uri? endpoint = Uri.tryParse(configuredUrl);
    if (endpoint == null || !endpoint.hasAuthority || endpoint.host.isEmpty) {
      return 'VISION_API_URL must be an absolute HTTPS endpoint for the Scene Description service.';
    }
    if (endpoint.scheme.toLowerCase() != 'https') {
      return 'VISION_API_URL must use HTTPS so captured images are not sent over an unencrypted connection.';
    }

    final bool hasUrlCredentials = endpoint.userInfo.isNotEmpty ||
        endpoint.queryParameters.keys.any(
          (String key) => _credentialQueryKeys.contains(key.toLowerCase()),
        );
    if (hasUrlCredentials) {
      return 'VISION_API_URL must not contain API keys or credentials. Keep private credentials out of the Flutter app and endpoint URL.';
    }
    return null;
  }

  @override
  bool get isConfigured => _configurationError == null;

  @override
  Future<SceneDescriptionResult> describeScene(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) async {
    final String? configurationError = _configurationError;
    if (configurationError != null) {
      return SceneDescriptionResult(
        description: '',
        detectedItems: const [],
        isConfigured: false,
        errorMessage: configurationError,
        failure: SceneFailure.notConfigured,
      );
    }

    final String? imageMimeType = _detectImageMimeType(imageBytes);
    if (imageMimeType == null) {
      return const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: true,
        errorMessage:
            'This photo is empty, invalid, or unsupported. Choose a JPEG, PNG, or WebP image and try again.',
        failure: SceneFailure.invalidImage,
      );
    }

    try {
      final String base64Image = base64Encode(imageBytes);
      final String langLabel = languageCode == 'ar' ? 'Arabic' : 'English';
      final Map<String, String> headers = {
        'Content-Type': 'application/json',
      };
      String? token;
      try {
        token = await tokenProvider?.call();
      } catch (_) {
        token = null;
      }
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      final http.Response response = await _client
          .post(
            Uri.parse(_apiUrl),
            headers: headers,
            body: jsonEncode({
              'model': _model,
              'response_format': {'type': 'json_object'},
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'text',
                      'text': 'Describe this scene concisely in $langLabel for a blind or low-vision user. '
                          'Return JSON with keys "description" (string) and "items" (array of up to 6 short object names).',
                    },
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url': 'data:$imageMimeType;base64,$base64Image',
                      },
                    },
                  ],
                },
              ],
            }),
          )
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _httpFailure(response.statusCode);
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
          failure: SceneFailure.emptyResult,
        );
      }

      final Map<String, dynamic> message = (choices.first
          as Map<String, dynamic>)['message'] as Map<String, dynamic>;
      final String content = (message['content'] as String? ?? '').trim();
      return _parseModelOutput(content);
    } on TimeoutException {
      return const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: true,
        errorMessage:
            'The scene description service took too long to respond. Please try again.',
        failure: SceneFailure.timeout,
      );
    } on FormatException {
      return _invalidResponse();
    } on TypeError {
      return _invalidResponse();
    } catch (_) {
      return const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: true,
        errorMessage:
            'Could not describe this scene. Check your connection and try again.',
        failure: SceneFailure.network,
      );
    }
  }

  SceneDescriptionResult _invalidResponse() => const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: true,
        errorMessage:
            'The vision service sent a response the app could not understand. Please try again later.',
        failure: SceneFailure.invalidResponse,
      );

  SceneDescriptionResult _httpFailure(int statusCode) {
    final (String message, SceneFailure failure) = switch (statusCode) {
      401 || 403 => (
          'The vision endpoint rejected the request. Private credentials must be configured on a trusted server, not in the app.',
          SceneFailure.unauthorized,
        ),
      413 => (
          'This photo is too large for the vision service. Take a new photo and try again.',
          SceneFailure.imageTooLarge,
        ),
      429 => (
          'The vision service is busy right now (HTTP 429). Please wait a moment and try again.',
          SceneFailure.rateLimited,
        ),
      _ => (
          'Vision service returned HTTP $statusCode. Please try again later.',
          SceneFailure.server,
        ),
    };
    return SceneDescriptionResult(
      description: '',
      detectedItems: const [],
      isConfigured: true,
      errorMessage: message,
      failure: failure,
    );
  }

  String? _detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff &&
        bytes[bytes.length - 2] == 0xff &&
        bytes[bytes.length - 1] == 0xd9) {
      return 'image/jpeg';
    }

    const List<int> pngSignature = [
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ];
    if (bytes.length >= 24 &&
        _startsWith(bytes, pngSignature) &&
        _asciiAt(bytes, 12, 4) == 'IHDR' &&
        _readUint32BigEndian(bytes, 16) > 0 &&
        _readUint32BigEndian(bytes, 20) > 0) {
      return 'image/png';
    }

    if (bytes.length >= 20 &&
        _asciiAt(bytes, 0, 4) == 'RIFF' &&
        _asciiAt(bytes, 8, 4) == 'WEBP' &&
        const {'VP8 ', 'VP8L', 'VP8X'}.contains(_asciiAt(bytes, 12, 4))) {
      final int riffSize = _readUint32LittleEndian(bytes, 4);
      final int firstChunkSize = _readUint32LittleEndian(bytes, 16);
      if (riffSize >= 12 &&
          riffSize + 8 <= bytes.length &&
          firstChunkSize > 0 &&
          firstChunkSize <= riffSize - 12 &&
          firstChunkSize + 20 <= bytes.length) {
        return 'image/webp';
      }
    }
    return null;
  }

  bool _startsWith(Uint8List bytes, List<int> signature) {
    for (int i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return false;
    }
    return true;
  }

  String _asciiAt(Uint8List bytes, int offset, int length) =>
      String.fromCharCodes(bytes.sublist(offset, offset + length));

  int _readUint32BigEndian(Uint8List bytes, int offset) =>
      (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];

  int _readUint32LittleEndian(Uint8List bytes, int offset) =>
      bytes[offset] |
      (bytes[offset + 1] << 8) |
      (bytes[offset + 2] << 16) |
      (bytes[offset + 3] << 24);

  SceneDescriptionResult _parseModelOutput(String raw) {
    if (raw.isEmpty) {
      return const SceneDescriptionResult(
        description: '',
        detectedItems: [],
        isConfigured: true,
        errorMessage: 'No description was returned.',
        failure: SceneFailure.emptyResult,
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
      if (description.isEmpty) {
        return const SceneDescriptionResult(
          description: '',
          detectedItems: [],
          isConfigured: true,
          errorMessage: 'No description was returned.',
          failure: SceneFailure.emptyResult,
        );
      }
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
