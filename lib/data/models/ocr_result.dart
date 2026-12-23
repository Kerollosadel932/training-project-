class OcrResult {
  const OcrResult({
    required this.lines,
    required this.isSupported,
    this.errorMessage,
    this.isRetryable = false,
  });

  final List<String> lines;
  final bool isSupported;
  final String? errorMessage;
  final bool isRetryable;

  String get fullText => lines.join('\n');
  bool get hasText => lines.isNotEmpty;
}
