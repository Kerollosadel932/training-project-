import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../mock/mock_audio_books.dart';
import '../models/audio_book.dart';

/// Reactive catalog and per-user audiobook state repository.
abstract class AudioLibraryRepository extends ChangeNotifier {
  AudioLibraryRepository.base();

  factory AudioLibraryRepository({List<AudioBook>? initialBooks}) =
      LocalAudioLibraryRepository;

  bool get isReady;
  String? get lastError;
  String? get activeBookId;

  List<AudioBook> getAll();
  List<AudioBook> getFavorites();
  AudioBook? getRecentlyPlayed();
  AudioBook? getById(String id);

  List<AudioBook> search({
    String query = '',
    AudioCategory? category,
    bool favoritesOnly = false,
  });

  Future<void> toggleFavorite(String bookId);
  Future<void> markPlayed(String bookId);
  Future<void> updateChapterProgress(
    String bookId, {
    required int chapter,
    double? progress,
  });
  Future<void> savePlaybackPosition(String bookId, {required int lineIndex});
  Future<void> flushPendingProgress() async {}

  Future<void> bindUser(String? uid);
  Future<void> clearUser();
}

/// Stores only account-specific Audio state in a UID-specific Hive box.
/// The catalog is read-only app content; its mock favorite/progress values are
/// cleared before any user's state is applied or persisted.
class LocalAudioLibraryRepository extends AudioLibraryRepository {
  LocalAudioLibraryRepository({
    List<AudioBook>? initialBooks,
    String? Function()? currentUid,
    Future<void> Function()? initializeDatabase,
    Future<Map?> Function(Box<Map> box, String key)? readRecord,
    Future<void> Function(
            Box<Map> box, String key, Map<String, dynamic> record)?
        writeRecord,
  })  : _catalog = List<AudioBook>.unmodifiable(
          (initialBooks ?? mockAudioBooks).map(_withoutUserState),
        ),
        _currentUid =
            currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _initializeDatabase = initializeDatabase ?? Hive.initFlutter,
        _readRecord = readRecord ?? _defaultReadRecord,
        _writeRecord = writeRecord ?? _defaultWriteRecord,
        super.base();

  static const String _recordKey = 'audio_user_state';
  static const int _schemaVersion = 1;

  static AudioBook _withoutUserState(AudioBook book) => book.copyWith(
        currentChapter: 1,
        currentLineIndex: 0,
        progress: 0,
        isFavorite: false,
        isRecentlyPlayed: false,
      );

  static Future<Map?> _defaultReadRecord(Box<Map> box, String key) async =>
      box.get(key);

  static Future<void> _defaultWriteRecord(
    Box<Map> box,
    String key,
    Map<String, dynamic> record,
  ) async {
    await box.put(key, record);
  }

  final List<AudioBook> _catalog;
  final String? Function() _currentUid;
  final Future<void> Function() _initializeDatabase;
  final Future<Map?> Function(Box<Map>, String) _readRecord;
  final Future<void> Function(Box<Map>, String, Map<String, dynamic>)
      _writeRecord;

  final List<AudioBook> _books = [];
  Map<String, Map<String, dynamic>> _userStates = {};
  Box<Map>? _box;
  String? _activeUid;
  String? _activeBookId;
  String? _lastError;
  bool _isReady = false;
  int _generation = 0;
  Future<void> _mutationQueue = Future<void>.value();
  Future<void> _bindingQueue = Future<void>.value();
  Future<void>? _databaseInitialization;

  @override
  bool get isReady => _isReady;

  @override
  String? get lastError => _lastError;

  @override
  String? get activeBookId {
    _requiredUid();
    return _activeBookId;
  }

  String _boxName(String uid) =>
      'guidepath_audio_${uid.codeUnits.map((int c) => c.toRadixString(16).padLeft(4, '0')).join()}';

  String _requiredUid() {
    final String? uid = _currentUid();
    if (!_isReady ||
        uid == null ||
        uid.isEmpty ||
        uid != _activeUid ||
        _box == null) {
      throw StateError('No active authenticated Audio user.');
    }
    return uid;
  }

  void _assertStillOwner(String uid, int generation, Box<Map> box) {
    if (generation != _generation ||
        uid != _activeUid ||
        _currentUid() != uid ||
        !identical(box, _box) ||
        !box.isOpen) {
      throw StateError('The active Audio account changed.');
    }
  }

  Map<String, Map<String, dynamic>> _decodeStates(Map? record) {
    if (record == null) return {};
    if (record['version'] != _schemaVersion || record['bookStates'] is! Map) {
      throw const FormatException('Audio database format is invalid.');
    }
    final Map rawStates = record['bookStates'] as Map;
    final Set<String> catalogIds =
        _catalog.map((AudioBook book) => book.id).toSet();
    return {
      for (final MapEntry<dynamic, dynamic> entry in rawStates.entries)
        if (entry.key is String &&
            catalogIds.contains(entry.key) &&
            entry.value is Map)
          entry.key as String: Map<String, dynamic>.from(entry.value as Map),
    };
  }

  String? _decodeActiveBook(Map? record) {
    final Object? id = record?['activeBookId'];
    if (id is String && _catalog.any((AudioBook book) => book.id == id)) {
      return id;
    }
    return null;
  }

  Map<String, dynamic> _encodeRecord(
    Map<String, Map<String, dynamic>> states,
    String? activeBookId,
  ) =>
      {
        'version': _schemaVersion,
        'activeBookId': activeBookId,
        'bookStates': states,
      };

  List<AudioBook> _booksWithStates(
    Map<String, Map<String, dynamic>> states,
    String? activeBookId,
  ) =>
      _catalog.map((AudioBook catalogBook) {
        final Map<String, dynamic>? state = states[catalogBook.id];
        final AudioBook book =
            state == null ? catalogBook : catalogBook.applyUserState(state);
        return book.copyWith(isRecentlyPlayed: book.id == activeBookId);
      }).toList();

  @override
  Future<void> bindUser(String? uid) async {
    final int generation = ++_generation;
    final Box<Map>? oldBox = _box;
    _box = null;
    _activeUid = null;
    _activeBookId = null;
    _userStates = {};
    _books.clear();
    _isReady = false;
    _lastError = null;
    notifyListeners();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;
    Box<Map>? openedBox;
    try {
      await previousBinding;
      await _mutationQueue;
      if (oldBox != null && oldBox.isOpen) await oldBox.close();
      if (generation != _generation || uid == null || uid.isEmpty) return;
      if (_currentUid() != uid) {
        throw _InvalidAudioUserException(
          'Cannot bind Audio to a different authenticated user.',
        );
      }
      try {
        await (_databaseInitialization ??= _initializeDatabase());
      } catch (_) {
        _databaseInitialization = null;
        rethrow;
      }
      openedBox = await Hive.openBox<Map>(_boxName(uid));
      if (generation != _generation || _currentUid() != uid) {
        await openedBox.close();
        return;
      }

      final Map? record = await _readRecord(openedBox, _recordKey);
      final Map<String, Map<String, dynamic>> states = _decodeStates(record);
      final String? activeBookId = _decodeActiveBook(record);
      if (generation != _generation || _currentUid() != uid) {
        await openedBox.close();
        return;
      }
      _box = openedBox;
      _activeUid = uid;
      _userStates = states;
      _activeBookId = activeBookId;
      _books.addAll(_booksWithStates(states, activeBookId));
      _isReady = true;
      notifyListeners();
    } catch (error) {
      if (openedBox != null &&
          openedBox.isOpen &&
          !identical(openedBox, _box)) {
        try {
          await openedBox.close();
        } catch (_) {
          // Preserve the original initialization error.
        }
      }
      if (generation == _generation) {
        _box = null;
        _activeUid = null;
        _activeBookId = null;
        _userStates = {};
        _books.clear();
        _isReady = false;
        _lastError = 'Audio library data could not be loaded.';
        notifyListeners();
      }
      if (error is _InvalidAudioUserException) rethrow;
    } finally {
      bindingComplete.complete();
    }
  }

  @override
  Future<void> clearUser() async {
    final int generation = ++_generation;
    final Box<Map>? oldBox = _box;
    _box = null;
    _activeUid = null;
    _activeBookId = null;
    _userStates = {};
    _books.clear();
    _isReady = false;
    _lastError = null;
    notifyListeners();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;
    try {
      await previousBinding;
      await _mutationQueue;
      if (generation == _generation && oldBox != null && oldBox.isOpen) {
        await oldBox.close();
      }
    } finally {
      bindingComplete.complete();
    }
  }

  @override
  List<AudioBook> getAll() {
    _requiredUid();
    return List<AudioBook>.unmodifiable(_books);
  }

  @override
  List<AudioBook> getFavorites() {
    _requiredUid();
    return _books
        .where((AudioBook book) => book.isFavorite)
        .toList(growable: false);
  }

  @override
  AudioBook? getRecentlyPlayed() {
    _requiredUid();
    if (_activeBookId == null) return null;
    return getById(_activeBookId!);
  }

  @override
  AudioBook? getById(String id) {
    _requiredUid();
    for (final AudioBook book in _books) {
      if (book.id == id) return book;
    }
    return null;
  }

  @override
  List<AudioBook> search({
    String query = '',
    AudioCategory? category,
    bool favoritesOnly = false,
  }) {
    _requiredUid();
    final String normalized = query.trim().toLowerCase();
    return _books.where((AudioBook book) {
      if (favoritesOnly && !book.isFavorite) return false;
      if (category != null && book.category != category) return false;
      if (normalized.isEmpty) return true;
      return book.title.toLowerCase().contains(normalized) ||
          book.author.toLowerCase().contains(normalized) ||
          book.category.label.toLowerCase().contains(normalized);
    }).toList(growable: false);
  }

  Future<void> _mutate(
    bool Function(
      List<AudioBook> nextBooks,
      Map<String, Map<String, dynamic>> nextStates,
      _ActiveAudioBook nextActiveBook,
    ) operation,
  ) {
    final String uid = _requiredUid();
    final Box<Map> box = _box!;
    final int generation = _generation;
    final Future<void> pending = _mutationQueue.then<void>((_) async {
      _assertStillOwner(uid, generation, box);
      final List<AudioBook> nextBooks = List<AudioBook>.from(_books);
      final Map<String, Map<String, dynamic>> nextStates = {
        for (final MapEntry<String, Map<String, dynamic>> entry
            in _userStates.entries)
          entry.key: Map<String, dynamic>.from(entry.value),
      };
      final _ActiveAudioBook nextActiveBook = _ActiveAudioBook(_activeBookId);
      final bool changed = operation(nextBooks, nextStates, nextActiveBook);
      if (!changed) return;
      try {
        await _writeRecord(
          box,
          _recordKey,
          _encodeRecord(nextStates, nextActiveBook.id),
        );
      } catch (_) {
        if (generation == _generation && uid == _activeUid) {
          _lastError = 'Audio library changes could not be saved.';
          notifyListeners();
        }
        rethrow;
      }
      _assertStillOwner(uid, generation, box);
      _books
        ..clear()
        ..addAll(nextBooks);
      _userStates = nextStates;
      _activeBookId = nextActiveBook.id;
      _lastError = null;
      notifyListeners();
    });
    _mutationQueue =
        pending.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  void _saveBookState(
    Map<String, Map<String, dynamic>> states,
    AudioBook book,
  ) {
    states[book.id] = book.toUserStateJson();
  }

  @override
  Future<void> toggleFavorite(String bookId) =>
      _mutate((books, states, active) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return false;
        final AudioBook updated = books[index].copyWith(
          isFavorite: !books[index].isFavorite,
        );
        books[index] = updated;
        _saveBookState(states, updated);
        return true;
      });

  @override
  Future<void> markPlayed(String bookId) => _mutate((books, states, active) {
        final int targetIndex =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (targetIndex < 0) return false;
        for (int index = 0; index < books.length; index++) {
          final bool recent = index == targetIndex;
          if (books[index].isRecentlyPlayed != recent || recent) {
            books[index] = books[index].copyWith(isRecentlyPlayed: recent);
            _saveBookState(states, books[index]);
          }
        }
        active.id = bookId;
        return true;
      });

  @override
  Future<void> updateChapterProgress(
    String bookId, {
    required int chapter,
    double? progress,
  }) =>
      _mutate((books, states, active) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return false;
        final AudioBook current = books[index];
        final int clampedChapter = chapter.clamp(1, current.totalChapters);
        final double computedProgress = progress ??
            (clampedChapter / current.totalChapters).clamp(0.05, 1.0);
        final AudioBook updated = current.copyWith(
          currentChapter: clampedChapter,
          currentLineIndex: 0,
          progress: computedProgress.clamp(0.0, 1.0),
          isRecentlyPlayed: true,
        );
        books[index] = updated;
        for (int other = 0; other < books.length; other++) {
          if (other != index && books[other].isRecentlyPlayed) {
            books[other] = books[other].copyWith(isRecentlyPlayed: false);
            _saveBookState(states, books[other]);
          }
        }
        _saveBookState(states, updated);
        active.id = bookId;
        return true;
      });

  @override
  Future<void> savePlaybackPosition(
    String bookId, {
    required int lineIndex,
  }) =>
      _mutate((books, states, active) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return false;
        final AudioBook current = books[index];
        final int maxLine = current.activeChapter.lines.isEmpty
            ? 0
            : current.activeChapter.lines.length - 1;
        final AudioBook updated = current.copyWith(
          currentLineIndex: lineIndex.clamp(0, maxLine),
          isRecentlyPlayed: true,
        );
        books[index] = updated;
        _saveBookState(states, updated);
        active.id = bookId;
        return true;
      });
}

class _ActiveAudioBook {
  _ActiveAudioBook(this.id);
  String? id;
}

class _InvalidAudioUserException extends StateError {
  _InvalidAudioUserException(super.message);
}
