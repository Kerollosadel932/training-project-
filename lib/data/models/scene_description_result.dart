/// Why a Scene Description request did not produce a description.
enum SceneFailure {
  notConfigured,
  invalidImage,
  imageTooLarge,
  unauthorized,
  rateLimited,
  timeout,
  network,
  server,
  invalidResponse,
  emptyResult,
}

class SceneDescriptionResult {
  const SceneDescriptionResult({
    required this.description,
    required this.detectedItems,
    required this.isConfigured,
    this.errorMessage,
    this.failure,
  });

  final String description;
  final List<String> detectedItems;
  final bool isConfigured;
  final String? errorMessage;
  final SceneFailure? failure;

  bool get hasContent => description.trim().isNotEmpty;

  /// Whether sending the same photo again could plausibly succeed.
  bool get canRetry {
    if (!isConfigured) return false;
    return switch (failure) {
      SceneFailure.invalidImage ||
      SceneFailure.imageTooLarge ||
      SceneFailure.notConfigured =>
        false,
      _ => true,
    };
  }
}
