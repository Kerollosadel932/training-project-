import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:guidepath/data/models/audio_book.dart';
import 'package:guidepath/data/repositories/audio_library_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late String? activeUid;
  late LocalAudioLibraryRepository repository;
  int testIndex = 0;

  LocalAudioLibraryRepository createRepository({
    Future<Map?> Function(Box<Map>, String)? readRecord,
    Future<void> Function(Box<Map>, String, Map<String, dynamic>)? writeRecord,
  }) =>
      LocalAudioLibraryRepository(
        currentUid: () => activeUid,
        initializeDatabase: () async {},
        readRecord: readRecord,
        writeRecord: writeRecord,
      );

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('guidepath-audio-test-');
    final Directory database =
        Directory('${root.path}${Platform.pathSeparator}database');
    await database.create(recursive: true);
    Hive.init(database.path);
  });

  setUp(() async {
    activeUid = 'audio-user-${testIndex++}';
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

  test('loads the catalog without assigning shared mock favorites or progress',
      () {
    expect(repository.getAll(), hasLength(8));
    expect(repository.getFavorites(), isEmpty);
    expect(repository.getRecentlyPlayed(), isNull);
    expect(repository.getById('book-quiet-garden')?.currentChapter, 1);
    expect(repository.getById('book-quiet-garden')?.progress, 0);
  });

  test('persists favorites, recent book, chapter progress, and line bookmark',
      () async {
    await repository.toggleFavorite('book-everyday-science');
    await repository.markPlayed('book-quiet-garden');
    await repository.updateChapterProgress('book-quiet-garden', chapter: 5);
    await repository.savePlaybackPosition('book-quiet-garden', lineIndex: 2);

    expect(repository.getFavorites().single.id, 'book-everyday-science');
    expect(repository.getRecentlyPlayed()?.id, 'book-quiet-garden');
    expect(repository.getById('book-quiet-garden')?.currentChapter, 5);
    expect(repository.getById('book-quiet-garden')?.currentLineIndex, 2);
    expect(repository.getById('book-quiet-garden')?.progress,
        closeTo(5 / 12, 0.001));

    await repository.clearUser();
    repository = createRepository();
    await repository.bindUser(activeUid);

    expect(repository.getFavorites().single.id, 'book-everyday-science');
    expect(repository.getRecentlyPlayed()?.id, 'book-quiet-garden');
    expect(repository.getById('book-quiet-garden')?.currentChapter, 5);
    expect(repository.getById('book-quiet-garden')?.currentLineIndex, 2);
    expect(repository.getById('book-quiet-garden')?.progress,
        closeTo(5 / 12, 0.001));
  });

  test('preserves search and category filtering with user-specific favorites',
      () async {
    await repository.toggleFavorite('book-everyday-science');
    expect(
        repository.search(query: 'Tarek').single.id, 'book-everyday-science');
    expect(
      repository
          .search(category: AudioCategory.learning, favoritesOnly: true)
          .map((AudioBook book) => book.id),
      ['book-everyday-science'],
    );
  });

  test('isolates user state when accounts switch and retains each account data',
      () async {
    await repository.toggleFavorite('book-quiet-garden');
    await repository.markPlayed('book-quiet-garden');
    final String userA = activeUid!;

    activeUid = 'audio-user-b-$testIndex';
    expect(() => repository.getFavorites(), throwsStateError);
    await repository.bindUser(activeUid);
    expect(repository.getFavorites(), isEmpty);
    expect(repository.getRecentlyPlayed(), isNull);
    await repository.toggleFavorite('book-sunrise-nile');

    activeUid = userA;
    await repository.bindUser(activeUid);
    expect(repository.getFavorites().map((book) => book.id),
        ['book-quiet-garden']);
    expect(repository.getRecentlyPlayed()?.id, 'book-quiet-garden');
  });

  test('sign-out detaches user data and rejects further reads or writes',
      () async {
    await repository.toggleFavorite('book-quiet-garden');
    activeUid = null;
    await repository.clearUser();

    expect(repository.isReady, isFalse);
    expect(() => repository.getAll(), throwsStateError);
    expect(
      () => repository.toggleFavorite('book-sunrise-nile'),
      throwsStateError,
    );
  });

  test('rejects a UID that does not match Firebase Auth', () async {
    activeUid = 'audio-auth-user';
    final LocalAudioLibraryRepository invalid = createRepository();
    await expectLater(invalid.bindUser('other-user'), throwsStateError);
    expect(invalid.isReady, isFalse);
    await invalid.clearUser();
  });

  test('surfaces Hive write failures without changing favorites', () async {
    final String uid = 'audio-write-failure-$testIndex';
    activeUid = uid;
    final LocalAudioLibraryRepository failing = createRepository(
      writeRecord: (box, key, record) async {
        throw const FileSystemException('simulated Hive write failure');
      },
    );
    await failing.bindUser(uid);
    await expectLater(
      failing.toggleFavorite('book-quiet-garden'),
      throwsA(isA<FileSystemException>()),
    );
    expect(failing.getById('book-quiet-garden')?.isFavorite, isFalse);
    expect(failing.lastError, isNotNull);
    await failing.clearUser();
  });

  test('handles Hive read failures as an unavailable library', () async {
    final LocalAudioLibraryRepository failing = createRepository(
      readRecord: (box, key) async {
        throw const FileSystemException('simulated Hive read failure');
      },
    );
    await failing.bindUser(activeUid);
    expect(failing.isReady, isFalse);
    expect(failing.lastError, isNotNull);
    expect(() => failing.getAll(), throwsStateError);
    await failing.clearUser();
  });
}
