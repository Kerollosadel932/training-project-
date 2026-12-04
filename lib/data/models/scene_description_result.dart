class SceneDescriptionResult {
  const SceneDescriptionResult({
    required this.description,
    required this.detectedItems,
    required this.isConfigured,
    this.errorMessage,
  });

  final String description;
  final List<String> detectedItems;
  final bool isConfigured;
  final String? errorMessage;

  bool get hasContent => description.trim().isNotEmpty;
}
