import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/scanned_document.dart';

class DocumentRepository {
  const DocumentRepository();

  static const String _documentsKey = 'guidepath_scanned_documents';

  Future<List<ScannedDocument>> getDocuments() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_documentsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => ScannedDocument.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDocuments(List<ScannedDocument> documents) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _documentsKey,
      jsonEncode(documents.map((d) => d.toJson()).toList()),
    );
  }

  Future<ScannedDocument> createDocument({
    required String name,
    List<DocumentPage> initialPages = const [],
  }) async {
    final List<ScannedDocument> docs = await getDocuments();
    final ScannedDocument created = ScannedDocument(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      createdAt: DateTime.now(),
      pages: List<DocumentPage>.from(initialPages),
    );
    docs.insert(0, created);
    await saveDocuments(docs);
    return created;
  }

  Future<ScannedDocument?> getDocumentById(String id) async {
    final List<ScannedDocument> docs = await getDocuments();
    for (final ScannedDocument doc in docs) {
      if (doc.id == id) return doc;
    }
    return null;
  }

  Future<void> updateDocument(ScannedDocument updated) async {
    final List<ScannedDocument> docs = await getDocuments();
    final int index = docs.indexWhere((d) => d.id == updated.id);
    if (index == -1) return;
    docs[index] = updated;
    await saveDocuments(docs);
  }

  Future<void> deleteDocument(String id) async {
    final List<ScannedDocument> docs = await getDocuments();
    docs.removeWhere((d) => d.id == id);
    await saveDocuments(docs);
  }
}
