import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/scanned_document.dart';
import 'document_image_store.dart';

abstract class DocumentRepository {
  factory DocumentRepository() = LocalDocumentRepository;

  Future<void> bindUser(String? uid);
  Future<void> clearUser();
  Future<List<ScannedDocument>> getDocuments();
  Future<ScannedDocument?> getDocumentById(String id);
  Future<ScannedDocument> createDocument({
    required String name,
    List<DocumentPage> initialPages = const [],
  });
  Future<void> updateDocument(ScannedDocument document);
  Future<void> deleteDocument(String id);
  Future<void> saveDocuments(List<ScannedDocument> documents);
  Future<DocumentPage> addPage(String documentId, Uint8List imageBytes);
}

/// User-scoped local metadata database with image files stored separately.
class LocalDocumentRepository implements DocumentRepository {
  LocalDocumentRepository({
    String? Function()? currentUid,
    Future<void> Function()? initializeDatabase,
    DocumentImageStore? imageStore,
  })  : _currentUid =
            currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _initializeDatabase = initializeDatabase ?? Hive.initFlutter,
        _imageStore = imageStore ?? createDocumentImageStore();

  final String? Function() _currentUid;
  final Future<void> Function() _initializeDatabase;
  final DocumentImageStore _imageStore;
  Box<Map>? _box;
  String? _activeUid;
  int _generation = 0;
  Future<void> _binding = Future<void>.value();

  String _requiredUid() {
    final String? current = _currentUid();
    if (current == null ||
        current.isEmpty ||
        current != _activeUid ||
        _box == null) {
      throw StateError('No active authenticated Documents user.');
    }
    return current;
  }

  String _boxName(String uid) => 'guidepath_documents_${_hex(uid)}';

  String _hex(String input) => input.codeUnits
      .map((int unit) => unit.toRadixString(16).padLeft(4, '0'))
      .join();

  Future<void> _closeBox(Box<Map>? oldBox) async {
    if (oldBox != null && oldBox.isOpen) await oldBox.close();
  }

  @override
  Future<void> bindUser(String? uid) async {
    final int generation = ++_generation;
    final Box<Map>? oldBox = _box;
    // Detach synchronously so no caller can access the previous account's data
    // while the old Hive box is being closed or a new one is opening.
    _box = null;
    _activeUid = null;
    final Future<void> previous = _binding;
    final Completer<void> completer = Completer<void>();
    _binding = completer.future;
    try {
      await previous;
      await _closeBox(oldBox);
      if (uid == null || uid.isEmpty) return;
      if (_currentUid() != uid) {
        throw StateError(
            'Cannot bind Documents to a different authenticated user.');
      }
      await _initializeDatabase();
      final Box<Map> opened = await Hive.openBox<Map>(_boxName(uid));
      if (generation != _generation || _currentUid() != uid) {
        await opened.close();
        return;
      }
      _box = opened;
      _activeUid = uid;
    } finally {
      completer.complete();
    }
  }

  @override
  Future<void> clearUser() async => bindUser(null);

  Box<Map> _requiredBox() {
    _requiredUid();
    return _box!;
  }

  List<Map<String, dynamic>> _records() => _requiredBox()
      .values
      .map((Map value) => Map<String, dynamic>.from(value))
      .toList();

  ScannedDocument _documentFromRecord(Map<String, dynamic> record) {
    final List<dynamic> rawPages =
        record['pages'] is List ? record['pages'] as List : const [];
    final List<DocumentPage> pages = rawPages
        .whereType<Map>()
        .map((Map page) => Map<String, dynamic>.from(page))
        .map((Map<String, dynamic> page) => DocumentPage(
              id: page['id'] is String ? page['id'] as String : '',
              localFileName: page['fileName'] is String
                  ? page['fileName'] as String
                  : null,
              rotationQuarterTurns: page['rotation'] is num
                  ? (page['rotation'] as num).toInt() % 4
                  : 0,
              addedAt: DateTime.fromMillisecondsSinceEpoch(
                page['addedAt'] is num ? (page['addedAt'] as num).toInt() : 0,
              ),
            ))
        .toList();
    return ScannedDocument(
      id: record['id'] is String ? record['id'] as String : '',
      name: record['name'] is String
          ? record['name'] as String
          : 'Untitled document',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        record['createdAt'] is num ? (record['createdAt'] as num).toInt() : 0,
      ),
      updatedAt: record['updatedAt'] is num
          ? DateTime.fromMillisecondsSinceEpoch(
              (record['updatedAt'] as num).toInt())
          : null,
      pages: pages,
    );
  }

  Map<String, dynamic> _recordFor(
          ScannedDocument document, List<DocumentPage> pages) =>
      {
        'id': document.id,
        'name': document.name,
        'createdAt': document.createdAt.millisecondsSinceEpoch,
        'updatedAt':
            (document.updatedAt ?? DateTime.now()).millisecondsSinceEpoch,
        'pages': pages.asMap().entries.map((entry) {
          final DocumentPage page = entry.value;
          return <String, dynamic>{
            'id': page.id,
            'order': entry.key,
            'rotation': page.rotationQuarterTurns % 4,
            'addedAt': page.addedAt.millisecondsSinceEpoch,
            if (page.localFileName != null) 'fileName': page.localFileName,
          };
        }).toList(),
      };

  Uint8List? _pageBytes(DocumentPage page) {
    if (page.cachedBytes != null) return page.cachedBytes;
    if (page.imageBase64.isEmpty) return null;
    try {
      return base64Decode(page.imageBase64);
    } on FormatException {
      throw const FormatException('Document page image is invalid.');
    }
  }

  Future<DocumentPage> _storePage(
      String uid, String documentId, DocumentPage page) async {
    final Uint8List? bytes = _pageBytes(page);
    if (bytes == null || bytes.isEmpty) {
      return DocumentPage(
        id: page.id,
        rotationQuarterTurns: page.rotationQuarterTurns % 4,
        addedAt: page.addedAt,
      );
    }
    final String fileName = await _imageStore.write(
      uid: uid,
      documentId: documentId,
      pageId: page.id,
      bytes: bytes,
    );
    return DocumentPage(
      id: page.id,
      localFileName: fileName,
      rotationQuarterTurns: page.rotationQuarterTurns % 4,
      addedAt: page.addedAt,
    );
  }

  Future<ScannedDocument> _loadImages(
      String uid, ScannedDocument document) async {
    final List<DocumentPage> pages = [];
    for (final DocumentPage page in document.pages) {
      final String? fileName = page.localFileName;
      if (fileName == null || fileName.isEmpty) {
        pages.add(page);
        continue;
      }
      final Uint8List? bytes = await _imageStore.read(
        uid: uid,
        documentId: document.id,
        fileName: fileName,
      );
      pages.add(bytes == null ? page : page.withCachedBytes(bytes));
    }
    return document.copyWith(pages: pages);
  }

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  @override
  Future<List<ScannedDocument>> getDocuments() async {
    _requiredUid();
    final List<ScannedDocument> docs = _records()
        .map(_documentFromRecord)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return docs;
  }

  @override
  Future<ScannedDocument?> getDocumentById(String id) async {
    final String uid = _requiredUid();
    final Map? raw = _requiredBox().get(id);
    if (raw == null) return null;
    final ScannedDocument document = await _loadImages(
      uid,
      _documentFromRecord(Map<String, dynamic>.from(raw)),
    );
    _requiredUid();
    return document;
  }

  @override
  Future<ScannedDocument> createDocument({
    required String name,
    List<DocumentPage> initialPages = const [],
  }) async {
    final String uid = _requiredUid();
    final DateTime now = DateTime.now();
    final ScannedDocument document = ScannedDocument(
      id: _newId('doc'),
      name: name.trim().isEmpty ? 'Untitled document' : name.trim(),
      createdAt: now,
      updatedAt: now,
      pages: initialPages,
    );
    final List<DocumentPage> storedPages = [];
    try {
      for (final DocumentPage page in initialPages) {
        storedPages.add(await _storePage(uid, document.id, page));
      }
      await _requiredBox().put(document.id, _recordFor(document, storedPages));
    } catch (_) {
      for (final DocumentPage page in storedPages) {
        if (page.localFileName != null) {
          await _imageStore.delete(
              uid: uid, documentId: document.id, fileName: page.localFileName!);
        }
      }
      rethrow;
    }
    final ScannedDocument result =
        await _loadImages(uid, document.copyWith(pages: storedPages));
    _requiredUid();
    return result;
  }

  @override
  Future<void> updateDocument(ScannedDocument updated) async {
    final String uid = _requiredUid();
    final Map? raw = _requiredBox().get(updated.id);
    if (raw == null) throw StateError('Document does not exist.');
    final ScannedDocument existing =
        _documentFromRecord(Map<String, dynamic>.from(raw));
    final Map<String, DocumentPage> oldById = {
      for (final p in existing.pages) p.id: p
    };
    final List<DocumentPage> storedPages = [];
    final List<String> newlyWrittenFiles = [];
    final DateTime now = DateTime.now();
    final ScannedDocument next = ScannedDocument(
      id: existing.id,
      name: updated.name,
      createdAt: existing.createdAt,
      updatedAt: now,
      pages: updated.pages,
    );
    try {
      for (final DocumentPage page in updated.pages) {
        final DocumentPage? old = oldById[page.id];
        final DocumentPage candidate = page.copyWith(
          localFileName: page.localFileName ?? old?.localFileName,
          cachedBytes: page.cachedBytes ?? old?.cachedBytes,
        );
        if (old != null &&
            old.localFileName != null &&
            candidate.localFileName == old.localFileName) {
          storedPages.add(DocumentPage(
            id: candidate.id,
            localFileName: old.localFileName,
            rotationQuarterTurns: candidate.rotationQuarterTurns % 4,
            addedAt: candidate.addedAt,
          ));
        } else if (_pageBytes(candidate) != null) {
          final DocumentPage stored =
              await _storePage(uid, updated.id, candidate);
          storedPages.add(stored);
          if (stored.localFileName != null &&
              stored.localFileName != old?.localFileName) {
            newlyWrittenFiles.add(stored.localFileName!);
          }
        } else {
          storedPages.add(DocumentPage(
            id: candidate.id,
            rotationQuarterTurns: candidate.rotationQuarterTurns % 4,
            addedAt: candidate.addedAt,
          ));
        }
      }
      await _requiredBox().put(updated.id, _recordFor(next, storedPages));
    } catch (_) {
      for (final String fileName in newlyWrittenFiles) {
        await _imageStore.delete(
            uid: uid, documentId: updated.id, fileName: fileName);
      }
      rethrow;
    }
    final Set<String> retained =
        storedPages.map((p) => p.localFileName).whereType<String>().toSet();
    for (final DocumentPage old in existing.pages) {
      if (old.localFileName != null && !retained.contains(old.localFileName)) {
        await _imageStore.delete(
            uid: uid, documentId: updated.id, fileName: old.localFileName!);
      }
    }
  }

  @override
  Future<void> deleteDocument(String id) async {
    final String uid = _requiredUid();
    final Box<Map> box = _requiredBox();
    final Map? raw = box.get(id);
    if (raw == null) return;
    final ScannedDocument document =
        _documentFromRecord(Map<String, dynamic>.from(raw));
    await box.delete(id);
    for (final DocumentPage page in document.pages) {
      if (page.localFileName != null) {
        await _imageStore.delete(
            uid: uid, documentId: id, fileName: page.localFileName!);
      }
    }
  }

  @override
  Future<void> saveDocuments(List<ScannedDocument> documents) async {
    final String uid = _requiredUid();
    final List<String> keep = documents.map((d) => d.id).toList();
    for (final ScannedDocument document in documents) {
      final Map? existing = _requiredBox().get(document.id);
      if (existing == null) {
        final List<DocumentPage> storedPages = [];
        try {
          for (final DocumentPage page in document.pages) {
            storedPages.add(await _storePage(uid, document.id, page));
          }
          await _requiredBox().put(
            document.id,
            _recordFor(document, storedPages),
          );
        } catch (_) {
          for (final DocumentPage page in storedPages) {
            if (page.localFileName != null) {
              await _imageStore.delete(
                uid: uid,
                documentId: document.id,
                fileName: page.localFileName!,
              );
            }
          }
          rethrow;
        }
      } else {
        await updateDocument(document);
      }
    }
    for (final String id in _requiredBox().keys.whereType<String>().toList()) {
      if (!keep.contains(id)) await deleteDocument(id);
    }
  }

  @override
  Future<DocumentPage> addPage(String documentId, Uint8List imageBytes) async {
    _requiredUid();
    final ScannedDocument? document = await getDocumentById(documentId);
    if (document == null) throw StateError('Document does not exist.');
    final DocumentPage page = DocumentPage(
      id: _newId('page'),
      cachedBytes: imageBytes,
      addedAt: DateTime.now(),
    );
    await updateDocument(document.copyWith(pages: [...document.pages, page]));
    final ScannedDocument? updated = await getDocumentById(documentId);
    return updated!.pages.last;
  }
}

/// Explicit legacy reader/writer for the old shared SharedPreferences format.
/// Production AppServices never selects this repository automatically.
class LegacySharedPreferencesDocumentRepository implements DocumentRepository {
  static const String storageKey = 'guidepath_scanned_documents';
  final List<ScannedDocument> _documents = [];

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? encoded = prefs.getString(storageKey);
    if (encoded == null) return;
    try {
      final Object? decoded = jsonDecode(encoded);
      if (decoded is List) {
        _documents
          ..clear()
          ..addAll(decoded.whereType<Map>().map((Map e) =>
              ScannedDocument.fromJson(Map<String, dynamic>.from(e))));
      }
    } on FormatException {
      // Keep malformed legacy bytes untouched for a future recovery/import flow.
    }
  }

  Future<void> _persist() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        storageKey, jsonEncode(_documents.map((d) => d.toJson()).toList()));
  }

  @override
  Future<void> bindUser(String? uid) async => _load();
  @override
  Future<void> clearUser() async => _documents.clear();
  @override
  Future<List<ScannedDocument>> getDocuments() async => List.of(_documents);
  @override
  Future<ScannedDocument?> getDocumentById(String id) async {
    for (final ScannedDocument document in _documents) {
      if (document.id == id) return document;
    }
    return null;
  }

  @override
  Future<ScannedDocument> createDocument(
      {required String name,
      List<DocumentPage> initialPages = const []}) async {
    final DateTime now = DateTime.now();
    final ScannedDocument document = ScannedDocument(
        id: 'legacy-${now.microsecondsSinceEpoch}',
        name: name,
        createdAt: now,
        updatedAt: now,
        pages: initialPages);
    _documents.insert(0, document);
    await _persist();
    return document;
  }

  @override
  Future<void> updateDocument(ScannedDocument document) async {
    final int index = _documents.indexWhere((d) => d.id == document.id);
    if (index < 0) throw StateError('Document does not exist.');
    _documents[index] = document;
    await _persist();
  }

  @override
  Future<void> deleteDocument(String id) async {
    _documents.removeWhere((d) => d.id == id);
    await _persist();
  }

  @override
  Future<void> saveDocuments(List<ScannedDocument> documents) async {
    _documents
      ..clear()
      ..addAll(documents);
    await _persist();
  }

  @override
  Future<DocumentPage> addPage(String documentId, Uint8List imageBytes) async {
    final ScannedDocument? document = await getDocumentById(documentId);
    if (document == null) throw StateError('Document does not exist.');
    final DateTime now = DateTime.now();
    final DocumentPage page = DocumentPage(
        id: 'legacy-page-${now.microsecondsSinceEpoch}',
        imageBase64: base64Encode(imageBytes),
        addedAt: now);
    await updateDocument(document.copyWith(pages: [...document.pages, page]));
    return page;
  }
}
