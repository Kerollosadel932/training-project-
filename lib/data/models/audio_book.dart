enum AudioCategory {
  novels('Novels'),
  healthWellness('Health & Wellness'),
  learning('Learning'),
  newsStories('News & Stories');

  const AudioCategory(this.label);

  final String label;
}

class AudioChapter {
  const AudioChapter({
    required this.title,
    required this.durationLabel,
    required this.lines,
  });

  final String title;
  final String durationLabel;
  final List<String> lines;
}

class AudioBook {
  const AudioBook({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.durationLabel,
    required this.coverColorValue,
    required this.currentChapter,
    required this.totalChapters,
    required this.remainingLabel,
    required this.progress,
    this.isFavorite = false,
    this.isRecentlyPlayed = false,
    required this.chapters,
  });

  final String id;
  final String title;
  final String author;
  final AudioCategory category;
  final String durationLabel;
  final int coverColorValue;
  final int currentChapter;
  final int totalChapters;
  final String remainingLabel;
  final double progress;
  final bool isFavorite;
  final bool isRecentlyPlayed;
  final List<AudioChapter> chapters;

  String get subtitle => '$author · $durationLabel';

  String get chapterProgressLabel =>
      'Chapter $currentChapter of $totalChapters · $remainingLabel';

  AudioChapter get activeChapter {
    if (chapters.isEmpty) {
      return AudioChapter(
        title: 'Chapter $currentChapter',
        durationLabel: remainingLabel,
        lines: [
          '$title by $author.',
          'Chapter $currentChapter of $totalChapters.',
        ],
      );
    }
    final int safeIndex = (currentChapter - 1).clamp(0, chapters.length - 1);
    return chapters[safeIndex];
  }

  AudioBook copyWith({
    String? title,
    String? author,
    AudioCategory? category,
    String? durationLabel,
    int? coverColorValue,
    int? currentChapter,
    int? totalChapters,
    String? remainingLabel,
    double? progress,
    bool? isFavorite,
    bool? isRecentlyPlayed,
    List<AudioChapter>? chapters,
  }) {
    return AudioBook(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      category: category ?? this.category,
      durationLabel: durationLabel ?? this.durationLabel,
      coverColorValue: coverColorValue ?? this.coverColorValue,
      currentChapter: currentChapter ?? this.currentChapter,
      totalChapters: totalChapters ?? this.totalChapters,
      remainingLabel: remainingLabel ?? this.remainingLabel,
      progress: progress ?? this.progress,
      isFavorite: isFavorite ?? this.isFavorite,
      isRecentlyPlayed: isRecentlyPlayed ?? this.isRecentlyPlayed,
      chapters: chapters ?? this.chapters,
    );
  }
}
