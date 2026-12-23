import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'document_image_store_contract.dart';

DocumentImageStore createDocumentImageStore() => IoDocumentImageStore();

class IoDocumentImageStore implements DocumentImageStore {
  IoDocumentImageStore({Future<Directory> Function()? documentsDirectory})
      : _documentsDirectory =
            documentsDirectory ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _documentsDirectory;

  String _key(String value) => value.codeUnits
      .map((unit) => unit.toRadixString(16).padLeft(4, '0'))
      .join();

  Future<Directory> _pageDirectory(String uid, String documentId) async {
    final Directory root = await _documentsDirectory();
    return Directory(
      '${root.path}${Platform.pathSeparator}guidepath_documents'
      '${Platform.pathSeparator}${_key(uid)}'
      '${Platform.pathSeparator}${_key(documentId)}',
    );
  }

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
    final Directory directory = await _pageDirectory(uid, documentId);
    await directory.create(recursive: true);
    final String fileName = '$pageId.page';
    final File target =
        File('${directory.path}${Platform.pathSeparator}$fileName');
    final File temporary = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      if (await target.exists()) await target.delete();
      await temporary.rename(target.path);
      return fileName;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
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
    final Directory directory = await _pageDirectory(uid, documentId);
    final File file =
        File('${directory.path}${Platform.pathSeparator}$fileName');
    if (!await file.exists()) return null;
    return file.readAsBytes();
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
    final Directory directory = await _pageDirectory(uid, documentId);
    final File file =
        File('${directory.path}${Platform.pathSeparator}$fileName');
    if (await file.exists()) await file.delete();
  }
}
