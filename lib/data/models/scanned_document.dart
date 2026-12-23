import 'dart:convert';
import 'dart:typed_data';

DateTime _parseDocumentDate(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
  if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
  return DateTime.now();
}

String? _normalizeOptionalString(Object? raw) {
  if (raw is! String) return null;
  final String trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String _stringOrDefault(Object? raw, [String fallback = '']) =>
    raw is String ? raw : fallback;

int _intOrDefault(Object? raw, [int fallback = 0]) =>
    raw is num ? raw.toInt() : fallback;

class DocumentPage {
  DocumentPage({
    required this.id,
    this.imageBase64 = '',
    this.imageUrl,
    this.storagePath,
    this.cachedBytes,
    this.localFileName,
    this.rotationQuarterTurns = 0,
    required this.addedAt,
  });

  final String id;
  final String imageBase64;
  final String? imageUrl;
  final String? storagePath;
  final Uint8List? cachedBytes;
  final String? localFileName;
  final int rotationQuarterTurns;
  final DateTime addedAt;

  bool get hasNetworkImage => imageUrl != null && imageUrl!.trim().isNotEmpty;
  bool get hasInlineImage => imageBase64.isNotEmpty;
  bool get hasImage =>
      hasNetworkImage ||
      hasInlineImage ||
      storagePath != null ||
      localFileName != null;

  Uint8List get bytes =>
      cachedBytes ??
      (imageBase64.isEmpty ? Uint8List(0) : base64Decode(imageBase64));

  DocumentPage withCachedBytes(Uint8List bytes) => DocumentPage(
        id: id,
        imageBase64: imageBase64,
        imageUrl: imageUrl,
        storagePath: storagePath,
        cachedBytes: bytes,
        localFileName: localFileName,
        rotationQuarterTurns: rotationQuarterTurns,
        addedAt: addedAt,
      );

  DocumentPage copyWith({
    String? imageBase64,
    String? imageUrl,
    String? storagePath,
    int? rotationQuarterTurns,
    bool clearImageUrl = false,
    bool clearStoragePath = false,
    Uint8List? cachedBytes,
    String? localFileName,
  }) =>
      DocumentPage(
        id: id,
        imageBase64: imageBase64 ?? this.imageBase64,
        imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
        storagePath:
            clearStoragePath ? null : (storagePath ?? this.storagePath),
        cachedBytes: cachedBytes ?? this.cachedBytes,
        localFileName: localFileName ?? this.localFileName,
        rotationQuarterTurns:
            (rotationQuarterTurns ?? this.rotationQuarterTurns) % 4,
        addedAt: addedAt,
      );

  /// Local JSON representation (retains optional base64 for local/offline mode).
  Map<String, dynamic> toJson() => {
        'id': id,
        'imageBase64': imageBase64,
        if (hasNetworkImage) 'imageUrl': imageUrl,
        if (storagePath != null && storagePath!.isNotEmpty)
          'storagePath': storagePath,
        if (localFileName != null) 'localFileName': localFileName,
        'rotationQuarterTurns': rotationQuarterTurns % 4,
        'addedAt': addedAt.toIso8601String(),
      };

  factory DocumentPage.fromJson(Map<String, dynamic> json) => DocumentPage(
        id: _stringOrDefault(json['id']),
        imageBase64: _stringOrDefault(json['imageBase64']),
        imageUrl: _normalizeOptionalString(json['imageUrl']),
        storagePath: _normalizeOptionalString(json['storagePath']),
        localFileName: _normalizeOptionalString(json['localFileName']),
        rotationQuarterTurns: _intOrDefault(json['rotationQuarterTurns']) % 4,
        addedAt: _parseDocumentDate(json['addedAt']),
      );
}

class ScannedDocument {
  const ScannedDocument({
    required this.id,
    required this.name,
    required this.createdAt,
    this.updatedAt,
    required this.pages,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final List<DocumentPage> pages;

  ScannedDocument copyWith({
    String? name,
    DateTime? updatedAt,
    List<DocumentPage>? pages,
  }) =>
      ScannedDocument(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        pages: pages ?? this.pages,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
        'pages': pages.map((p) => p.toJson()).toList(),
      };

  factory ScannedDocument.fromJson(Map<String, dynamic> json) =>
      ScannedDocument(
        id: _stringOrDefault(json['id']),
        name: _stringOrDefault(json['name']),
        createdAt: _parseDocumentDate(json['createdAt']),
        updatedAt: json['updatedAt'] == null
            ? null
            : _parseDocumentDate(json['updatedAt']),
        pages: (json['pages'] is List ? json['pages'] as List : const [])
            .whereType<Map>()
            .map((e) => DocumentPage.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}
