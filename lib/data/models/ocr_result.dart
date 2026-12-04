class OcrResult {
  const OcrResult({
    required this.lines,
    required this.isSupported,
    this.errorMessage,
  });

  final List<String> lines;
  final bool isSupported;
  final String? errorMessage;

  String get fullText => lines.join('\n');
  bool get hasText => lines.isNotEmpty;
}
