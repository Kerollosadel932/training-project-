import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:guidepath/data/models/scene_description_result.dart';
import 'package:guidepath/services/vision_service.dart';

void main() {
  const String endpoint = 'https://vision.example.test/v1/chat/completions';
  final Uint8List validPng = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgR9awAAAABJRU5ErkJggg==',
  ));

  http.Response successResponse() => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'description': 'A chair is beside a table.',
                  'items': ['chair', 'table'],
                }),
              },
            },
          ],
        }),
        200,
      );

  test('posts the image and returns a parsed English/Arabic description',
      () async {
    final Uint8List image = validPng;
    http.Request? capturedRequest;
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: endpoint,
      client: MockClient((http.Request request) async {
        capturedRequest = request;
        return successResponse();
      }),
    );

    final result = await service.describeScene(image, languageCode: 'ar');

    expect(service.isConfigured, isTrue);
    expect(result.isConfigured, isTrue);
    expect(result.description, 'A chair is beside a table.');
    expect(result.detectedItems, ['chair', 'table']);
    expect(capturedRequest!.url, Uri.parse(endpoint));
    expect(capturedRequest!.headers['authorization'], isNull);
    expect(capturedRequest!.body, contains('Arabic'));
    expect(capturedRequest!.body, contains('data:image/png;base64,'));
    expect(capturedRequest!.body, contains(base64Encode(image)));
  });

  test('detects JPEG, PNG, and WebP MIME types from image bytes', () async {
    final List<({Uint8List bytes, String mimeType})> samples = [
      (
        bytes: Uint8List.fromList(
            [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0xff, 0xd9]),
        mimeType: 'image/jpeg',
      ),
      (bytes: validPng, mimeType: 'image/png'),
      (
        bytes: Uint8List.fromList([
          0x52,
          0x49,
          0x46,
          0x46,
          0x11,
          0x00,
          0x00,
          0x00,
          0x57,
          0x45,
          0x42,
          0x50,
          0x56,
          0x50,
          0x38,
          0x4c,
          0x05,
          0x00,
          0x00,
          0x00,
          0x2f,
          0x00,
          0x00,
          0x00,
          0x00,
        ]),
        mimeType: 'image/webp',
      ),
    ];

    for (final sample in samples) {
      String? requestBody;
      final ConfigurableVisionService service = ConfigurableVisionService(
        apiUrl: endpoint,
        client: MockClient((http.Request request) async {
          requestBody = request.body;
          return successResponse();
        }),
      );

      final result = await service.describeScene(sample.bytes);

      expect(result.hasContent, isTrue);
      expect(requestBody, contains('data:${sample.mimeType};base64,'));
    }
  });

  test('reports missing endpoint configuration without making a request',
      () async {
    bool requested = false;
    final ConfigurableVisionService service = ConfigurableVisionService(
      client: MockClient((_) async {
        requested = true;
        return http.Response('', 200);
      }),
    );

    final result = await service.describeScene(validPng);

    expect(service.isConfigured, isFalse);
    expect(result.isConfigured, isFalse);
    expect(
      result.errorMessage,
      contains('Set VISION_API_URL to a trusted HTTPS endpoint'),
    );
    expect(requested, isFalse);
  });

  test('rejects an unencrypted endpoint', () async {
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: 'http://vision.example.test/describe',
    );

    final result = await service.describeScene(validPng);

    expect(service.isConfigured, isFalse);
    expect(result.isConfigured, isFalse);
    expect(result.errorMessage, contains('must use HTTPS'));
  });

  test('rejects credentials embedded in the endpoint URL', () async {
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: 'https://vision.example.test/describe?api_key=private-value',
    );

    final result = await service.describeScene(validPng);

    expect(service.isConfigured, isFalse);
    expect(result.errorMessage, contains('must not contain API keys'));
    expect(result.errorMessage, isNot(contains('private-value')));
  });

  test('rejects invalid or unsupported image bytes without a request',
      () async {
    bool requested = false;
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: endpoint,
      client: MockClient((_) async {
        requested = true;
        return successResponse();
      }),
    );

    final result = await service.describeScene(Uint8List.fromList([1, 2, 3]));

    expect(result.isConfigured, isTrue);
    expect(result.hasContent, isFalse);
    expect(result.errorMessage, contains('JPEG, PNG, or WebP'));
    expect(requested, isFalse);
  });

  test('returns an explicit empty-response error', () async {
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: endpoint,
      client: MockClient((_) async => http.Response('{"choices":[]}', 200)),
    );

    final result = await service.describeScene(validPng);

    expect(result.hasContent, isFalse);
    expect(result.errorMessage, contains('empty response'));
  });

  test('reports network failures with a safe retry message', () async {
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: endpoint,
      client: MockClient((_) async {
        throw http.ClientException('socket details');
      }),
    );

    final result = await service.describeScene(validPng);

    expect(result.isConfigured, isTrue);
    expect(result.errorMessage, contains('Check your connection'));
    expect(result.errorMessage, isNot(contains('socket details')));
  });

  test('reports service API errors without exposing response bodies', () async {
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: endpoint,
      client: MockClient(
          (_) async => http.Response('private upstream diagnostics', 503)),
    );

    final result = await service.describeScene(validPng);

    expect(result.errorMessage, contains('HTTP 503'));
    expect(
        result.errorMessage, isNot(contains('private upstream diagnostics')));
  });

  test('does not suggest embedding credentials when endpoint rejects request',
      () async {
    final ConfigurableVisionService service = ConfigurableVisionService(
      apiUrl: endpoint,
      client: MockClient((_) async => http.Response('unauthorized body', 401)),
    );

    final result = await service.describeScene(validPng);

    expect(result.errorMessage, contains('trusted server'));
    expect(result.errorMessage, isNot(contains('unauthorized body')));
  });

  group('failure states', () {
    ConfigurableVisionService serviceWith(
      http.Client client, {
      Future<String?> Function()? tokenProvider,
      Duration? timeout,
    }) =>
        ConfigurableVisionService(
          apiUrl: endpoint,
          client: client,
          tokenProvider: tokenProvider,
          timeout: timeout,
        );

    test('reports a timeout as a retryable timeout failure', () async {
      final service = serviceWith(
        MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 20),
      );

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.timeout);
      expect(result.errorMessage, contains('took too long'));
      expect(result.canRetry, isTrue);
    });

    test('reports network failures with the network failure type', () async {
      final service = serviceWith(
        MockClient((_) async => throw http.ClientException('socket details')),
      );

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.network);
      expect(result.canRetry, isTrue);
    });

    test('reports a non-JSON success body as an invalid response', () async {
      final service = serviceWith(
        MockClient((_) async => http.Response('<html>oops</html>', 200)),
      );

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.invalidResponse);
      expect(result.hasContent, isFalse);
      expect(result.errorMessage, isNot(contains('oops')));
    });

    test('reports a JSON body with the wrong shape as an invalid response',
        () async {
      final service = serviceWith(
        MockClient((_) async => http.Response('[1, 2, 3]', 200)),
      );

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.invalidResponse);
    });

    test('reports an empty description as an empty result', () async {
      final service = serviceWith(
        MockClient((_) async => http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode({'description': '  ', 'items': []}),
                    },
                  },
                ],
              }),
              200,
            )),
      );

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.emptyResult);
      expect(result.hasContent, isFalse);
    });

    test('maps HTTP 429 to a rate-limited failure', () async {
      final service =
          serviceWith(MockClient((_) async => http.Response('slow', 429)));

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.rateLimited);
      expect(result.canRetry, isTrue);
    });

    test('maps HTTP 413 to a non-retryable image-too-large failure', () async {
      final service =
          serviceWith(MockClient((_) async => http.Response('big', 413)));

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.imageTooLarge);
      expect(result.canRetry, isFalse);
    });

    test('maps HTTP 500 to a server failure', () async {
      final service =
          serviceWith(MockClient((_) async => http.Response('boom', 500)));

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.server);
      expect(result.errorMessage, contains('HTTP 500'));
    });

    test('does not allow retry for a not-configured service', () async {
      final service = ConfigurableVisionService(apiUrl: '');

      final result = await service.describeScene(validPng);

      expect(result.failure, SceneFailure.notConfigured);
      expect(result.canRetry, isFalse);
    });

    test('sends the Firebase ID token as a Bearer header when available',
        () async {
      http.Request? captured;
      final service = serviceWith(
        MockClient((http.Request request) async {
          captured = request;
          return successResponse();
        }),
        tokenProvider: () async => 'id-token-123',
      );

      final result = await service.describeScene(validPng);

      expect(result.hasContent, isTrue);
      expect(captured!.headers['authorization'], 'Bearer id-token-123');
    });

    test('still sends the request when the token provider fails', () async {
      http.Request? captured;
      final service = serviceWith(
        MockClient((http.Request request) async {
          captured = request;
          return successResponse();
        }),
        tokenProvider: () async => throw StateError('no user'),
      );

      final result = await service.describeScene(validPng);

      expect(result.hasContent, isTrue);
      expect(captured!.headers.containsKey('authorization'), isFalse);
    });
  });
}
