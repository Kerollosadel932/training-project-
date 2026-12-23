import 'dart:typed_data';

import 'package:guidepath/data/models/scanned_document.dart';
import 'package:guidepath/data/repositories/document_repository.dart';

class FakeDocumentRepository implements DocumentRepository {
  final List<ScannedDocument> _documents = [];

  @override
  Future<void> bindUser(String? uid) async {}

  @override
  Future<void> clearUser() async {}

  @override
  Future<List<ScannedDocument>> getDocuments() async => List.of(_documents);

  @override
  Future<ScannedDocument?> getDocumentById(String id) async {
    for (final document in _documents) {
      if (document.id == id) return document;
    }
    return null;
  }

  @override
  Future<ScannedDocument> createDocument({
    required String name,
    List<DocumentPage> initialPages = const [],
  }) async {
    final DateTime now = DateTime.now();
    final document = ScannedDocument(
      id: 'doc-${now.microsecondsSinceEpoch}',
      name: name,
      createdAt: now,
      updatedAt: now,
      pages: List.of(initialPages),
    );
    _documents.insert(0, document);
    return document;
  }

  @override
  Future<void> updateDocument(ScannedDocument updated) async {
    final int index = _documents.indexWhere((doc) => doc.id == updated.id);
    if (index >= 0) _documents[index] = updated;
  }

  @override
  Future<void> deleteDocument(String id) async {
    _documents.removeWhere((doc) => doc.id == id);
  }

  @override
  Future<void> saveDocuments(List<ScannedDocument> documents) async {
    _documents
      ..clear()
      ..addAll(documents);
  }

  @override
  Future<DocumentPage> addPage(String documentId, Uint8List imageBytes) async {
    final page = DocumentPage(
      id: 'page-${DateTime.now().microsecondsSinceEpoch}',
      imageBase64: '',
      cachedBytes: imageBytes,
      addedAt: DateTime.now(),
    );
    final ScannedDocument? document = await getDocumentById(documentId);
    if (document != null) {
      await updateDocument(document.copyWith(pages: [...document.pages, page]));
    }
    return page;
  }
}
