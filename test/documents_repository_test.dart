import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:guidepath/data/models/scanned_document.dart';
import 'package:guidepath/data/repositories/document_image_store.dart';
import 'package:guidepath/data/repositories/document_image_store_io.dart';
import 'package:guidepath/data/repositories/document_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late String? activeUid;
  late String userAUid;
  late LocalDocumentRepository repository;
  late IoDocumentImageStore images;
  int testIndex = 0;

  LocalDocumentRepository createRepository() => LocalDocumentRepository(
        currentUid: () => activeUid,
        initializeDatabase: () async {},
        imageStore: images,
      );

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('guidepath-documents-test-');
    final Directory database =
        Directory('${root.path}${Platform.pathSeparator}database');
    await database.create(recursive: true);
    Hive.init(database.path);
  });

  setUp(() async {
    userAUid = 'user-a-$testIndex';
    testIndex++;
    activeUid = userAUid;
    images = IoDocumentImageStore(documentsDirectory: () async => root);
    repository = createRepository();
    await repository.bindUser(activeUid);
  });

  tearDown(() async {
    await repository.clearUser();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('creates and retrieves document metadata', () async {
    final ScannedDocument created =
        await repository.createDocument(name: 'Passport');
    final List<ScannedDocument> docs = await repository.getDocuments();
    expect(docs, hasLength(1));
    expect(docs.single.id, created.id);
    expect(docs.single.name, 'Passport');
    expect(docs.single.pages, isEmpty);
    expect(await repository.getDocumentById(created.id), isNotNull);
  });

  test('renames a document and updates page rotation and order', () async {
    final ScannedDocument doc =
        await repository.createDocument(name: 'Old name');
    final DocumentPage first =
        await repository.addPage(doc.id, Uint8List.fromList([1, 2, 3]));
    final DocumentPage second =
        await repository.addPage(doc.id, Uint8List.fromList([4, 5, 6]));
    final ScannedDocument current = (await repository.getDocumentById(doc.id))!;
    await repository.updateDocument(current.copyWith(
      name: 'New name',
      pages: [
        current.pages[1].copyWith(rotationQuarterTurns: 2),
        current.pages[0],
      ],
    ));
    final ScannedDocument updated = (await repository.getDocumentById(doc.id))!;
    expect(updated.name, 'New name');
    expect(updated.pages.map((p) => p.id), [second.id, first.id]);
    expect(updated.pages.first.rotationQuarterTurns, 2);
  });

  test('adds and deletes a page and its image file', () async {
    final ScannedDocument doc = await repository.createDocument(name: 'Images');
    final DocumentPage page =
        await repository.addPage(doc.id, Uint8List.fromList([8, 9, 10]));
    final String fileName = page.localFileName!;
    expect(page.bytes, [8, 9, 10]);
    await repository.updateDocument(
        (await repository.getDocumentById(doc.id))!.copyWith(pages: const []));
    expect((await repository.getDocumentById(doc.id))!.pages, isEmpty);
    expect(
      await images.read(uid: userAUid, documentId: doc.id, fileName: fileName),
      isNull,
    );
  });

  test('deletes document metadata and associated page files', () async {
    final ScannedDocument doc = await repository.createDocument(name: 'Delete');
    final DocumentPage page =
        await repository.addPage(doc.id, Uint8List.fromList([11, 12]));
    final String fileName = page.localFileName!;
    await repository.deleteDocument(doc.id);
    expect(await repository.getDocumentById(doc.id), isNull);
    expect(
        await images.read(
            uid: userAUid, documentId: doc.id, fileName: fileName),
        isNull);
  });

  test('metadata and page files persist after repository recreation', () async {
    final ScannedDocument doc =
        await repository.createDocument(name: 'Persisted');
    await repository.addPage(doc.id, Uint8List.fromList([21, 22, 23]));
    await repository.clearUser();
    repository = createRepository();
    await repository.bindUser(activeUid);
    final ScannedDocument? reopened = await repository.getDocumentById(doc.id);
    expect(reopened?.name, 'Persisted');
    expect(reopened?.pages.single.bytes, [21, 22, 23]);
  });

  test('isolates documents between Firebase UIDs', () async {
    final ScannedDocument docA =
        await repository.createDocument(name: 'A private');
    activeUid = 'user-b-$testIndex';
    await repository.bindUser(activeUid);
    expect(await repository.getDocuments(), isEmpty);
    await repository.createDocument(name: 'B private');
    activeUid = userAUid;
    await repository.bindUser(activeUid);
    expect((await repository.getDocuments()).map((d) => d.name), ['A private']);
    expect(await repository.getDocumentById(docA.id), isNotNull);
  });

  test('switching accounts clears previous in-memory account data', () async {
    await repository.createDocument(name: 'A only');
    activeUid = 'user-b-$testIndex';
    await repository.bindUser(activeUid);
    expect(await repository.getDocuments(), isEmpty);
  });

  test('sign-out clears displayed repository data and rejects reads', () async {
    await repository.createDocument(name: 'Sensitive');
    activeUid = null;
    await repository.clearUser();
    await expectLater(repository.getDocuments(), throwsStateError);
  });

  test('rejects a bind for a UID that is not currently authenticated',
      () async {
    await expectLater(repository.bindUser('user-b'), throwsStateError);
    await expectLater(repository.getDocuments(), throwsStateError);
  });

  test('reports image file write failures without saving document metadata',
      () async {
    final LocalDocumentRepository failing = LocalDocumentRepository(
      currentUid: () => activeUid,
      initializeDatabase: () async {},
      imageStore: _FailingImageStore(),
    );
    await failing.bindUser(activeUid);
    await expectLater(
      failing.createDocument(
        name: 'Failed image',
        initialPages: [
          DocumentPage(
              id: 'page-fail',
              cachedBytes: Uint8List.fromList([1]),
              addedAt: DateTime.now()),
        ],
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await failing.getDocuments(), isEmpty);
    await failing.clearUser();
  });
}

class _FailingImageStore implements DocumentImageStore {
  @override
  Future<void> delete(
      {required String uid,
      required String documentId,
      required String fileName}) async {}

  @override
  Future<Uint8List?> read(
          {required String uid,
          required String documentId,
          required String fileName}) async =>
      null;

  @override
  Future<String> write(
      {required String uid,
      required String documentId,
      required String pageId,
      required Uint8List bytes}) async {
    throw const FileSystemException('simulated local storage failure');
  }
}
