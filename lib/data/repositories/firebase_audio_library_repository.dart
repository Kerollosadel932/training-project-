import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../mock/mock_audio_books.dart';
import '../models/audio_book.dart';
import '../sync/firestore_cloud_collection.dart';
import '../sync/hive_legacy_data.dart';
import '../sync/user_sync_store.dart';
import 'audio_library_repository.dart';

/// Production [AudioLibraryRepository] keeping the audio catalog static/local
/// while synchronizing all user-specific state under
/// `users/{uid}/audioProgress/{audioId}`.
class FirebaseAudioLibraryRepository extends AudioLibraryRepository {
  FirebaseAudioLibraryRepository({
    List<AudioBook>? initialBooks,
    FirebaseFirestore? firestore,
    CloudCollection? cloudCollection,
    UserSyncStore? syncStore,
    LegacyDataReader? legacyData,
    String? Function()? currentUid,
    DateTime Function()? clock,
    Duration progressSyncDebounce = const Duration(seconds: 2),
  })  : _catalog = List<AudioBook>.unmodifiable(
          (initialBooks ?? mockAudioBooks).map(_withoutUserState),
        ),
        _cloud = cloudCollection ??
            FirestoreCloudCollection(
              collectionName: collectionName,
              firestore: firestore,
            ),
        _syncStore =
            syncStore ?? HiveUserSyncStore(boxPrefix: 'guidepath_sync_audio'),
        _legacyData = legacyData ?? HiveLegacyData(),
        _currentUid =
            currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _clock = clock ?? DateTime.now,
        _progressSyncDebounce = progressSyncDebounce,
        super.base();

  static const String collectionName = 'audioProgress';
  static const String _syncDomain = 'audioProgress';

  static AudioBook _withoutUserState(AudioBook book) => AudioBook(
        id: book.id,
        title: book.title,
        author: book.author,
        category: book.category,
        durationLabel: book.durationLabel,
        coverColorValue: book.coverColorValue,
        currentChapter: 1,
        currentLineIndex: 0,
        totalChapters: book.totalChapters,
        remainingLabel: book.remainingLabel,
        progress: 0.0,
        isFavorite: false,
        isRecentlyPlayed: false,
        lastPlayedAt: null,
        updatedAt: null,
        chapters: book.chapters,
      );

  final List<AudioBook> _catalog;
  final CloudCollection _cloud;
  final UserSyncStore _syncStore;
  final LegacyDataReader _legacyData;
  final String? Function() _currentUid;
  final DateTime Function() _clock;
  final Duration _progressSyncDebounce;

  final List<AudioBook> _books = [];
  UserSyncState _syncState = UserSyncState();
  StreamSubscription<Map<String, Map<String, dynamic>>>? _subscription;
  Timer? _progressFlushTimer;
  String? _activeUid;
  String? _activeBookId;
  String? _lastError;
  bool _isReady = false;
  int _generation = 0;
  bool _disposed = false;
  Future<void> _bindingQueue = Future<void>.value();
  Future<void> _mutationQueue = Future<void>.value();
  Future<void>? _flushInFlight;

  @override
  bool get isReady => _isReady;

  @override
  String? get lastError => _lastError;

  @override
  String? get activeBookId {
    _requiredUid();
    return _activeBookId;
  }

  String _requiredUid() {
    final String? uid = _currentUid();
    if (!_isReady || uid == null || uid.isEmpty || uid != _activeUid) {
      throw StateError('No active authenticated Audio user.');
    }
    return uid;
  }

  void _assertStillOwner(String uid, int generation) {
    if (_disposed ||
        generation != _generation ||
        uid != _activeUid ||
        _currentUid() != uid) {
      throw StateError('The active Audio account changed.');
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  bool _isCatalogId(String id) =>
      _catalog.any((AudioBook book) => book.id == id);

  int _recordTimestampMs(Map<String, dynamic> data) {
    final Object? raw = data['updatedAt'];
    if (raw is int) return raw;
    if (raw is String) {
      final DateTime? parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.millisecondsSinceEpoch;
    }
    if (raw is DateTime) return raw.millisecondsSinceEpoch;
    final Object? lastPlayed = data['lastPlayedAt'];
    if (lastPlayed is int) return lastPlayed;
    if (lastPlayed is String) {
      final DateTime? parsed = DateTime.tryParse(lastPlayed);
      if (parsed != null) return parsed.millisecondsSinceEpoch;
    }
    return 0;
  }

  int _lastPlayedTimestampMs(Map<String, dynamic> data) {
    final Object? raw = data['lastPlayedAt'];
    if (raw is int) return raw;
    if (raw is String) {
      final DateTime? parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.millisecondsSinceEpoch;
    }
    if (raw is DateTime) return raw.millisecondsSinceEpoch;
    return -1;
  }

  Map<String, dynamic> _encodeUserState(
    AudioBook book, {
    required DateTime updatedAt,
  }) {
    final AudioBook stamped = book.copyWith(updatedAt: updatedAt);
    return {
      'audioId': stamped.id,
      'isFavorite': stamped.isFavorite,
      'currentChapter': stamped.currentChapter.clamp(1, stamped.totalChapters),
      'currentLineIndex': stamped.currentLineIndex.clamp(0, 100000),
      'progress': stamped.progress.clamp(0.0, 1.0),
      'lastPlayedAt': stamped.lastPlayedAt?.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  String? _deriveActiveBookId(Map<String, Map<String, dynamic>> states) {
    String? latestId;
    int latestTs = -1;
    for (final MapEntry<String, Map<String, dynamic>> entry in states.entries) {
      if (!_isCatalogId(entry.key)) continue;
      final int ts = _lastPlayedTimestampMs(entry.value);
      if (ts > latestTs) {
        latestTs = ts;
        latestId = entry.key;
      }
    }
    if (latestId != null) return latestId;

    // Fallback for legacy records without lastPlayedAt.
    for (final MapEntry<String, Map<String, dynamic>> entry in states.entries) {
      if (_isCatalogId(entry.key) && entry.value['isRecentlyPlayed'] == true) {
        return entry.key;
      }
    }
    return null;
  }

  List<AudioBook> _rebuildBooksFromState(UserSyncState state) {
    final String? derivedActive = _deriveActiveBookId(state.records);
    _activeBookId = derivedActive;
    return _catalog.map((AudioBook catalogBook) {
      final Map<String, dynamic>? userState = state.records[catalogBook.id];
      final AudioBook merged = userState == null
          ? catalogBook
          : catalogBook.applyUserState(userState);
      return merged.copyWith(isRecentlyPlayed: merged.id == derivedActive);
    }).toList();
  }

  void _mergeCloudSnapshot(
    UserSyncState state,
    Map<String, Map<String, dynamic>> cloudDocs,
  ) {
    for (final MapEntry<String, Map<String, dynamic>> entry
        in cloudDocs.entries) {
      final String audioId = entry.key;
      if (!_isCatalogId(audioId)) continue;
      final Map<String, dynamic> remote = entry.value;
      final int remoteTs = _recordTimestampMs(remote);

      if (state.hasPendingUpsert(audioId)) {
        final Map<String, dynamic>? local = state.records[audioId];
        final int localTs = local == null ? 0 : _recordTimestampMs(local);
        if (localTs >= remoteTs) {
          continue;
        }
      }

      final Map<String, dynamic>? local = state.records[audioId];
      final int localTs = local == null ? -1 : _recordTimestampMs(local);
      if (remoteTs >= localTs) {
        state.records[audioId] = Map<String, dynamic>.from(remote);
      }
    }
  }

  @override
  Future<void> bindUser(String? uid) async {
    final int generation = ++_generation;
    _progressFlushTimer?.cancel();
    _progressFlushTimer = null;
    final StreamSubscription<Map<String, Map<String, dynamic>>>? oldSub =
        _subscription;
    _subscription = null;

    // Clear previous account state synchronously before any async I/O.
    _activeUid = null;
    _activeBookId = null;
    _syncState = UserSyncState();
    _books.clear();
    _isReady = false;
    _lastError = null;
    _safeNotify();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;

    try {
      await oldSub?.cancel();
      await previousBinding;
      await _mutationQueue;
      await _syncStore.close();

      if (_disposed ||
          generation != _generation ||
          uid == null ||
          uid.isEmpty) {
        return;
      }
      if (_currentUid() != uid) {
        throw StateError(
          'Cannot bind Audio to a different authenticated user.',
        );
      }

      await _syncStore.open(uid);
      if (_disposed || generation != _generation || _currentUid() != uid) {
        await _syncStore.close();
        return;
      }

      final UserSyncState loadedState = await _syncStore.loadState(_syncDomain);
      if (_disposed || generation != _generation || _currentUid() != uid) {
        await _syncStore.close();
        return;
      }

      _syncState = loadedState;
      _activeUid = uid;
      _books
        ..clear()
        ..addAll(_rebuildBooksFromState(loadedState));
      _isReady = true;
      _safeNotify();

      // Fetch initial cloud state & perform one-time safe legacy migration.
      Map<String, Map<String, dynamic>>? cloudDocs;
      bool cloudAvailable = false;
      try {
        cloudDocs = await _cloud.fetchAll(uid);
        cloudAvailable = true;
      } catch (e) {
        debugPrint('Audio initial Firestore fetch failed: $e');
        if (generation == _generation && uid == _activeUid) {
          _lastError = 'Working offline. Audio progress will sync later.';
        }
      }
      if (_disposed || generation != _generation || _currentUid() != uid) {
        return;
      }

      if (cloudDocs != null) {
        _mergeCloudSnapshot(_syncState, cloudDocs);
        _syncState.lastSyncedAtMs = _clock().millisecondsSinceEpoch;
      }

      if (!_syncState.migrationCompleted) {
        try {
          final LegacyAudioSnapshot legacy =
              await _legacyData.readAudioStates(uid);
          if (_disposed || generation != _generation || _currentUid() != uid) {
            return;
          }
          bool queuedAny = false;
          final DateTime migrationNow = _clock();
          for (final MapEntry<String, Map<String, dynamic>> entry
              in legacy.bookStates.entries) {
            final String bookId = entry.key;
            if (!_isCatalogId(bookId)) continue;
            // Never overwrite existing cloud records.
            if (cloudDocs != null && cloudDocs.containsKey(bookId)) continue;
            // Do not overwrite newer local records.
            if (_syncState.records.containsKey(bookId)) continue;

            final AudioBook base = _catalog.firstWhere((b) => b.id == bookId);
            final bool wasActive = legacy.activeBookId == bookId ||
                entry.value['isRecentlyPlayed'] == true;
            final AudioBook merged = base.applyUserState(entry.value).copyWith(
                  lastPlayedAt: wasActive
                      ? (base.applyUserState(entry.value).lastPlayedAt ??
                          migrationNow)
                      : base.applyUserState(entry.value).lastPlayedAt,
                  updatedAt: migrationNow,
                );
            final Map<String, dynamic> encoded =
                _encodeUserState(merged, updatedAt: migrationNow);
            _syncState.enqueueUpsert(
              bookId,
              encoded,
              migrationNow.millisecondsSinceEpoch,
            );
            queuedAny = true;
          }
          if (cloudAvailable && !queuedAny) {
            _syncState.migrationCompleted = true;
          }
          await _syncStore.saveState(_syncDomain, _syncState);
          if (cloudAvailable && queuedAny) {
            final bool allFlushed = await _flushPendingOps(uid, generation);
            if (allFlushed && generation == _generation && uid == _activeUid) {
              _syncState.migrationCompleted = true;
              await _syncStore.saveState(_syncDomain, _syncState);
            }
          }
        } catch (e) {
          debugPrint('Audio legacy migration skipped due to error: $e');
        }
      } else {
        await _syncStore.saveState(_syncDomain, _syncState);
        if (cloudAvailable && _syncState.pendingOps.isNotEmpty) {
          await _flushPendingOps(uid, generation);
        }
      }

      if (_disposed || generation != _generation || _currentUid() != uid) {
        return;
      }

      _books
        ..clear()
        ..addAll(_rebuildBooksFromState(_syncState));
      if (cloudAvailable) {
        _lastError = null;
      }
      _safeNotify();

      _subscription = _cloud.watch(
        uid,
        onData: (Map<String, Map<String, dynamic>> docs) {
          if (_disposed || generation != _generation || _currentUid() != uid) {
            return;
          }
          unawaited(_handleRemoteSnapshot(uid, generation, docs));
        },
        onError: (Object error) {
          if (_disposed || generation != _generation || _currentUid() != uid) {
            return;
          }
          debugPrint('Audio Firestore listener error: $error');
          _lastError = 'Audio sync interrupted. Progress is saved locally.';
          _safeNotify();
        },
      );
    } catch (e) {
      debugPrint('Audio bindUser failed: $e');
      if (generation == _generation) {
        _activeUid = null;
        _activeBookId = null;
        _syncState = UserSyncState();
        _books.clear();
        _isReady = false;
        _lastError = 'Audio library data could not be loaded.';
        _safeNotify();
      }
      if (e is StateError &&
          e.message.contains('different authenticated user')) {
        rethrow;
      }
    } finally {
      bindingComplete.complete();
    }
  }

  Future<void> _handleRemoteSnapshot(
    String uid,
    int generation,
    Map<String, Map<String, dynamic>> docs,
  ) async {
    try {
      _assertStillOwner(uid, generation);
      _mergeCloudSnapshot(_syncState, docs);
      _syncState.lastSyncedAtMs = _clock().millisecondsSinceEpoch;
      await _syncStore.saveState(_syncDomain, _syncState);
      _assertStillOwner(uid, generation);
      _books
        ..clear()
        ..addAll(_rebuildBooksFromState(_syncState));
      _lastError = null;
      _safeNotify();
      if (_syncState.pendingOps.isNotEmpty) {
        unawaited(_flushPendingOps(uid, generation));
      }
    } on StateError {
      // Account changed while processing snapshot; safely discard.
    } catch (e) {
      debugPrint('Audio snapshot apply failed: $e');
    }
  }

  @override
  Future<void> clearUser() async {
    final int generation = ++_generation;
    _progressFlushTimer?.cancel();
    _progressFlushTimer = null;
    final StreamSubscription<Map<String, Map<String, dynamic>>>? oldSub =
        _subscription;
    _subscription = null;
    _activeUid = null;
    _activeBookId = null;
    _syncState = UserSyncState();
    _books.clear();
    _isReady = false;
    _lastError = null;
    _safeNotify();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;
    try {
      await oldSub?.cancel();
      await previousBinding;
      await _mutationQueue;
      if (generation == _generation) {
        await _syncStore.close();
      }
    } finally {
      bindingComplete.complete();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _progressFlushTimer?.cancel();
    _progressFlushTimer = null;
    final StreamSubscription<Map<String, Map<String, dynamic>>>? sub =
        _subscription;
    _subscription = null;
    unawaited(sub?.cancel());
    unawaited(_syncStore.close());
    super.dispose();
  }

  Future<bool> _flushPendingOps(String uid, int generation) {
    final Future<void>? existing = _flushInFlight;
    if (existing != null) {
      return existing.then(
        (_) =>
            generation == _generation &&
            uid == _activeUid &&
            _syncState.pendingOps.isEmpty,
      );
    }

    bool allSucceeded = true;
    final Future<void> run = () async {
      try {
        final List<PendingSyncOp> snapshot =
            List<PendingSyncOp>.from(_syncState.pendingOps);
        for (final PendingSyncOp op in snapshot) {
          if (_disposed || generation != _generation || _currentUid() != uid) {
            allSucceeded = false;
            return;
          }
          try {
            if (op.type == SyncOpType.delete) {
              await _cloud.deleteDoc(uid, op.id);
            } else if (op.data != null) {
              await _cloud.setDoc(uid, op.id, op.data!, merge: true);
            }
            if (_disposed ||
                generation != _generation ||
                _currentUid() != uid) {
              allSucceeded = false;
              return;
            }
            _syncState.acknowledgeOp(op);
            await _syncStore.saveState(_syncDomain, _syncState);
          } catch (e) {
            debugPrint(
              'Audio pending ${op.type.name} for ${op.id} deferred: $e',
            );
            allSucceeded = false;
            if (generation == _generation && uid == _activeUid) {
              _lastError =
                  'Audio progress saved locally. Waiting to sync online.';
              _safeNotify();
            }
            return;
          }
        }
        if (generation == _generation &&
            uid == _activeUid &&
            _syncState.pendingOps.isEmpty) {
          _lastError = null;
          _safeNotify();
        }
      } finally {
        _flushInFlight = null;
      }
    }();

    _flushInFlight = run;
    return run.then((_) => allSucceeded);
  }

  void _scheduleThrottledFlush(String uid, int generation) {
    _progressFlushTimer?.cancel();
    _progressFlushTimer = Timer(_progressSyncDebounce, () {
      if (_disposed || generation != _generation || _currentUid() != uid) {
        return;
      }
      unawaited(_flushPendingOps(uid, generation));
    });
  }

  @override
  Future<void> flushPendingProgress() async {
    _progressFlushTimer?.cancel();
    _progressFlushTimer = null;
    final String? uid = _activeUid;
    if (!_isReady || uid == null || uid.isEmpty || _currentUid() != uid) {
      return;
    }
    await _flushPendingOps(uid, _generation);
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

  Future<void> _mutate({
    required bool immediateCloudSync,
    required AudioBook? Function(List<AudioBook> books, DateTime now) operation,
  }) {
    final String uid = _requiredUid();
    final int generation = _generation;

    final Future<void> pending = _mutationQueue.then<void>((_) async {
      _assertStillOwner(uid, generation);
      final DateTime now = _clock();
      final List<AudioBook> nextBooks = List<AudioBook>.from(_books);
      final AudioBook? updated = operation(nextBooks, now);
      if (updated == null) return;

      final Map<String, dynamic> encoded =
          _encodeUserState(updated, updatedAt: now);
      _syncState.enqueueUpsert(
        updated.id,
        encoded,
        now.millisecondsSinceEpoch,
      );
      await _syncStore.saveState(_syncDomain, _syncState);

      _assertStillOwner(uid, generation);
      _books
        ..clear()
        ..addAll(_rebuildBooksFromState(_syncState));
      _safeNotify();

      if (immediateCloudSync) {
        _progressFlushTimer?.cancel();
        _progressFlushTimer = null;
        await _flushPendingOps(uid, generation);
      } else {
        _scheduleThrottledFlush(uid, generation);
      }
    });

    _mutationQueue =
        pending.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  @override
  Future<void> toggleFavorite(String bookId) {
    return _mutate(
      immediateCloudSync: true,
      operation: (List<AudioBook> books, DateTime now) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return null;
        final AudioBook updated = books[index].copyWith(
          isFavorite: !books[index].isFavorite,
          updatedAt: now,
        );
        books[index] = updated;
        return updated;
      },
    );
  }

  @override
  Future<void> markPlayed(String bookId) {
    return _mutate(
      immediateCloudSync: true,
      operation: (List<AudioBook> books, DateTime now) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return null;
        final AudioBook updated = books[index].copyWith(
          isRecentlyPlayed: true,
          lastPlayedAt: now,
          updatedAt: now,
        );
        books[index] = updated;
        return updated;
      },
    );
  }

  @override
  Future<void> updateChapterProgress(
    String bookId, {
    required int chapter,
    double? progress,
  }) {
    return _mutate(
      immediateCloudSync: true,
      operation: (List<AudioBook> books, DateTime now) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return null;
        final AudioBook current = books[index];
        final int clampedChapter = chapter.clamp(1, current.totalChapters);
        final double computedProgress = progress ??
            (clampedChapter / current.totalChapters).clamp(0.05, 1.0);
        final AudioBook updated = current.copyWith(
          currentChapter: clampedChapter,
          currentLineIndex: 0,
          progress: computedProgress.clamp(0.0, 1.0),
          isRecentlyPlayed: true,
          lastPlayedAt: now,
          updatedAt: now,
        );
        books[index] = updated;
        return updated;
      },
    );
  }

  @override
  Future<void> savePlaybackPosition(
    String bookId, {
    required int lineIndex,
  }) {
    return _mutate(
      // Throttled to avoid excessive Firestore writes during active playback;
      // local cache is updated immediately and flushed on pause/stop/dispose.
      immediateCloudSync: false,
      operation: (List<AudioBook> books, DateTime now) {
        final int index =
            books.indexWhere((AudioBook book) => book.id == bookId);
        if (index < 0) return null;
        final AudioBook current = books[index];
        final int maxLine = current.activeChapter.lines.isEmpty
            ? 0
            : current.activeChapter.lines.length - 1;
        final int clampedLine = lineIndex.clamp(0, maxLine);
        final double chapterFraction = current.activeChapter.lines.isEmpty
            ? 0.0
            : (clampedLine + 1) / current.activeChapter.lines.length;
        final double computedProgress =
            ((current.currentChapter - 1 + chapterFraction) /
                    current.totalChapters)
                .clamp(0.0, 1.0);
        final AudioBook updated = current.copyWith(
          currentLineIndex: clampedLine,
          progress: computedProgress,
          isRecentlyPlayed: true,
          lastPlayedAt: now,
          updatedAt: now,
        );
        books[index] = updated;
        return updated;
      },
    );
  }
}
