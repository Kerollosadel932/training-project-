import 'dart:typed_data';

abstract interface class DocumentImageStore {
  Future<String> write({
    required String uid,
    required String documentId,
    required String pageId,
    required Uint8List bytes,
  });

  Future<Uint8List?> read({
    required String uid,
    required String documentId,
    required String fileName,
  });

  Future<void> delete({
    required String uid,
    required String documentId,
    required String fileName,
  });
}
