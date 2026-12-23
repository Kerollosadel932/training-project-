import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';

import 'document_image_store_contract.dart';

DocumentImageStore createDocumentImageStore() => WebDocumentImageStore();

class WebDocumentImageStore implements DocumentImageStore {
  static const String _boxName = 'guidepath_document_page_files';

  Future<Box<Uint8List>> get _box async => Hive.isBoxOpen(_boxName)
      ? Hive.box<Uint8List>(_boxName)
      : Hive.openBox<Uint8List>(_boxName);

  String _key(String uid, String documentId, String fileName) =>
      '$uid/$documentId/$fileName';

  @override
  Future<String> write({
    required String uid,
    required String documentId,
    required String pageId,
    required Uint8List bytes,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(pageId)) {
      throw ArgumentError.value(
          pageId, 'pageId', 'Invalid local page identifier.');
    }
    final String fileName = '$pageId.page';
    await (await _box).put(_key(uid, documentId, fileName), bytes);
    return fileName;
  }

  @override
  Future<Uint8List?> read({
    required String uid,
    required String documentId,
    required String fileName,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]+\.page$').hasMatch(fileName)) {
      throw ArgumentError.value(
          fileName, 'fileName', 'Invalid local page filename.');
    }
    return (await _box).get(_key(uid, documentId, fileName));
  }

  @override
  Future<void> delete({
    required String uid,
    required String documentId,
    required String fileName,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]+\.page$').hasMatch(fileName)) {
      throw ArgumentError.value(
          fileName, 'fileName', 'Invalid local page filename.');
    }
    await (await _box).delete(_key(uid, documentId, fileName));
  }
}
