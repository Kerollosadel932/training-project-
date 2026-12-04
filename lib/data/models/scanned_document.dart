import 'dart:convert';
import 'dart:typed_data';

class DocumentPage {
  DocumentPage({
    required this.id,
    required this.imageBase64,
    this.rotationQuarterTurns = 0,
    required this.addedAt,
  });

  final String id;
  final String imageBase64;
  final int rotationQuarterTurns;
  final DateTime addedAt;

  Uint8List? _cachedBytes;

  Uint8List get bytes => _cachedBytes ??= base64Decode(imageBase64);

  DocumentPage copyWith({
    String? imageBase64,
    int? rotationQuarterTurns,
  }) =>
      DocumentPage(
        id: id,
        imageBase64: imageBase64 ?? this.imageBase64,
        rotationQuarterTurns:
            (rotationQuarterTurns ?? this.rotationQuarterTurns) % 4,
        addedAt: addedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'imageBase64': imageBase64,
        'rotationQuarterTurns': rotationQuarterTurns,
        'addedAt': addedAt.toIso8601String(),
      };

  factory DocumentPage.fromJson(Map<String, dynamic> json) => DocumentPage(
        id: json['id'] as String? ?? '',
        imageBase64: json['imageBase64'] as String? ?? '',
        rotationQuarterTurns: (json['rotationQuarterTurns'] as num?)?.toInt() ?? 0,
        addedAt: DateTime.tryParse(json['addedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

class ScannedDocument {
  const ScannedDocument({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.pages,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final List<DocumentPage> pages;

  ScannedDocument copyWith({
    String? name,
    List<DocumentPage>? pages,
  }) =>
      ScannedDocument(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        pages: pages ?? this.pages,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'pages': pages.map((p) => p.toJson()).toList(),
      };

  factory ScannedDocument.fromJson(Map<String, dynamic> json) =>
      ScannedDocument(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        pages: (json['pages'] as List<dynamic>? ?? [])
            .map((e) => DocumentPage.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
