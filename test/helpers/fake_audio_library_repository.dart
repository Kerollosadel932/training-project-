import 'package:guidepath/data/mock/mock_audio_books.dart';
import 'package:guidepath/data/models/audio_book.dart';
import 'package:guidepath/data/repositories/audio_library_repository.dart';

class FakeAudioLibraryRepository extends AudioLibraryRepository {
  FakeAudioLibraryRepository({List<AudioBook>? books})
      : _books = List<AudioBook>.from(books ?? mockAudioBooks),
        super.base() {
    for (final AudioBook book in _books) {
      if (book.isRecentlyPlayed) {
        _activeBookId = book.id;
        break;
      }
    }
  }

  final List<AudioBook> _books;
  String? _activeBookId;

  @override
  bool get isReady => true;

  @override
  String? get lastError => null;

  @override
  String? get activeBookId => _activeBookId;

  @override
  Future<void> bindUser(String? uid) async {}

  @override
  Future<void> clearUser() async {}

  @override
  List<AudioBook> getAll() => List<AudioBook>.unmodifiable(_books);

  @override
  List<AudioBook> getFavorites() =>
      _books.where((AudioBook book) => book.isFavorite).toList(growable: false);

  @override
  AudioBook? getRecentlyPlayed() {
    for (final AudioBook book in _books) {
      if (book.id == _activeBookId || book.isRecentlyPlayed) return book;
    }
    return null;
  }

  @override
  AudioBook? getById(String id) {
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

  void _save(AudioBook updated) {
    final int index =
        _books.indexWhere((AudioBook book) => book.id == updated.id);
    if (index >= 0) _books[index] = updated;
  }

  @override
  Future<void> toggleFavorite(String bookId) async {
    final AudioBook? book = getById(bookId);
    if (book == null) return;
    _save(book.copyWith(isFavorite: !book.isFavorite));
    notifyListeners();
  }

  @override
  Future<void> markPlayed(String bookId) async {
    if (getById(bookId) == null) return;
    for (final AudioBook book in List<AudioBook>.from(_books)) {
      _save(book.copyWith(isRecentlyPlayed: book.id == bookId));
    }
    _activeBookId = bookId;
    notifyListeners();
  }

  @override
  Future<void> updateChapterProgress(
    String bookId, {
    required int chapter,
    double? progress,
  }) async {
    final AudioBook? current = getById(bookId);
    if (current == null) return;
    final int clampedChapter = chapter.clamp(1, current.totalChapters);
    _save(current.copyWith(
      currentChapter: clampedChapter,
      currentLineIndex: 0,
      progress:
          progress ?? (clampedChapter / current.totalChapters).clamp(0.05, 1.0),
      isRecentlyPlayed: true,
    ));
    for (final AudioBook book in List<AudioBook>.from(_books)) {
      if (book.id != bookId && book.isRecentlyPlayed) {
        _save(book.copyWith(isRecentlyPlayed: false));
      }
    }
    _activeBookId = bookId;
    notifyListeners();
  }

  @override
  Future<void> savePlaybackPosition(String bookId,
      {required int lineIndex}) async {
    final AudioBook? current = getById(bookId);
    if (current == null) return;
    final int maxLine = current.activeChapter.lines.isEmpty
        ? 0
        : current.activeChapter.lines.length - 1;
    _save(current.copyWith(
      currentLineIndex: lineIndex.clamp(0, maxLine),
      isRecentlyPlayed: true,
    ));
    _activeBookId = bookId;
    notifyListeners();
  }
}
