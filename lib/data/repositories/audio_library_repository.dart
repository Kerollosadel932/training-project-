import 'package:flutter/foundation.dart';

import '../mock/mock_audio_books.dart';
import '../models/audio_book.dart';

/// In-memory repository holding audiobook catalog, favorites, and playback progress.
class AudioLibraryRepository extends ChangeNotifier {
  AudioLibraryRepository({List<AudioBook>? initialBooks})
      : _books = List<AudioBook>.from(initialBooks ?? mockAudioBooks);

  final List<AudioBook> _books;
  String? _activeBookId;

  String? get activeBookId => _activeBookId;

  List<AudioBook> getAll() => List<AudioBook>.unmodifiable(_books);

  List<AudioBook> getFavorites() =>
      _books.where((book) => book.isFavorite).toList(growable: false);

  AudioBook? getRecentlyPlayed() {
    for (final AudioBook book in _books) {
      if (book.isRecentlyPlayed) return book;
    }
    return _books.isEmpty ? null : _books.first;
  }

  AudioBook? getById(String id) {
    for (final AudioBook book in _books) {
      if (book.id == id) return book;
    }
    return null;
  }

  List<AudioBook> search({
    String query = '',
    AudioCategory? category,
    bool favoritesOnly = false,
  }) {
    final String normalized = query.trim().toLowerCase();
    return _books.where((book) {
      if (favoritesOnly && !book.isFavorite) return false;
      if (category != null && book.category != category) return false;
      if (normalized.isEmpty) return true;
      return book.title.toLowerCase().contains(normalized) ||
          book.author.toLowerCase().contains(normalized) ||
          book.category.label.toLowerCase().contains(normalized);
    }).toList(growable: false);
  }

  void toggleFavorite(String bookId) {
    final int index = _books.indexWhere((b) => b.id == bookId);
    if (index == -1) return;
    _books[index] = _books[index].copyWith(
      isFavorite: !_books[index].isFavorite,
    );
    notifyListeners();
  }

  void markPlayed(String bookId) {
    _activeBookId = bookId;
    for (int i = 0; i < _books.length; i++) {
      final bool shouldBeRecent = _books[i].id == bookId;
      if (_books[i].isRecentlyPlayed != shouldBeRecent) {
        _books[i] = _books[i].copyWith(isRecentlyPlayed: shouldBeRecent);
      }
    }
    notifyListeners();
  }

  void updateChapterProgress(
    String bookId, {
    required int chapter,
    double? progress,
  }) {
    final int index = _books.indexWhere((b) => b.id == bookId);
    if (index == -1) return;
    final AudioBook current = _books[index];
    final int clampedChapter = chapter.clamp(1, current.totalChapters);
    final double computedProgress = progress ??
        (clampedChapter / current.totalChapters).clamp(0.05, 1.0);
    _books[index] = current.copyWith(
      currentChapter: clampedChapter,
      progress: computedProgress.clamp(0.0, 1.0),
      isRecentlyPlayed: true,
    );
    for (int i = 0; i < _books.length; i++) {
      if (i != index && _books[i].isRecentlyPlayed) {
        _books[i] = _books[i].copyWith(isRecentlyPlayed: false);
      }
    }
    _activeBookId = bookId;
    notifyListeners();
  }
}
