enum AudioCategory {
  novels('Novels'),
  healthWellness('Health & Wellness'),
  learning('Learning'),
  newsStories('News & Stories');

  const AudioCategory(this.label);

  final String label;

  static AudioCategory fromName(String? raw) {
    for (final AudioCategory value in AudioCategory.values) {
      if (value.name == raw) return value;
    }
    return AudioCategory.novels;
  }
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

  Map<String, dynamic> toJson() => {
        'title': title,
        'durationLabel': durationLabel,
        'lines': lines,
      };

  factory AudioChapter.fromJson(Map<String, dynamic> json) => AudioChapter(
        title: json['title'] as String? ?? '',
        durationLabel: json['durationLabel'] as String? ?? '',
        lines: (json['lines'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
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
    this.currentLineIndex = 0,
    required this.totalChapters,
    required this.remainingLabel,
    required this.progress,
    this.isFavorite = false,
    this.isRecentlyPlayed = false,
    this.lastPlayedAt,
    this.updatedAt,
    required this.chapters,
  });

  final String id;
  final String title;
  final String author;
  final AudioCategory category;
  final String durationLabel;
  final int coverColorValue;
  final int currentChapter;
  final int currentLineIndex;
  final int totalChapters;
  final String remainingLabel;
  final double progress;
  final bool isFavorite;
  final bool isRecentlyPlayed;
  final DateTime? lastPlayedAt;
  final DateTime? updatedAt;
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
    int? currentLineIndex,
    int? totalChapters,
    String? remainingLabel,
    double? progress,
    bool? isFavorite,
    bool? isRecentlyPlayed,
    DateTime? lastPlayedAt,
    DateTime? updatedAt,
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
      currentLineIndex: currentLineIndex ?? this.currentLineIndex,
      totalChapters: totalChapters ?? this.totalChapters,
      remainingLabel: remainingLabel ?? this.remainingLabel,
      progress: progress ?? this.progress,
      isFavorite: isFavorite ?? this.isFavorite,
      isRecentlyPlayed: isRecentlyPlayed ?? this.isRecentlyPlayed,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      chapters: chapters ?? this.chapters,
    );
  }

  /// User-specific state payload synced to `users/{uid}/audioProgress/{audioId}`.
  Map<String, dynamic> toUserStateJson({DateTime? fallbackUpdatedAt}) {
    final DateTime? effectiveUpdatedAt = updatedAt ?? fallbackUpdatedAt;
    return {
      'audioId': id,
      'isFavorite': isFavorite,
      'currentChapter': currentChapter.clamp(1, totalChapters),
      'currentLineIndex': currentLineIndex.clamp(0, 100000),
      'progress': progress.clamp(0.0, 1.0),
      'lastPlayedAt': lastPlayedAt?.toIso8601String(),
      if (effectiveUpdatedAt != null)
        'updatedAt': effectiveUpdatedAt.toIso8601String(),
    };
  }

  /// Returns a copy merged with persisted per-user state fields.
  AudioBook applyUserState(Map<String, dynamic> json) {
    final int nextChapter =
        ((json['currentChapter'] as num?)?.toInt() ?? currentChapter)
            .clamp(1, totalChapters);
    final double nextProgress =
        ((json['progress'] as num?)?.toDouble() ?? progress).clamp(0.0, 1.0);
    final AudioBook updated = copyWith(
      isFavorite: json['isFavorite'] as bool? ?? isFavorite,
      currentChapter: nextChapter,
      currentLineIndex:
          ((json['currentLineIndex'] as num?)?.toInt() ?? currentLineIndex)
              .clamp(0, 100000),
      progress: nextProgress,
      isRecentlyPlayed: json['isRecentlyPlayed'] as bool? ?? isRecentlyPlayed,
      lastPlayedAt:
          _parseOptionalDateTime(json['lastPlayedAt']) ?? lastPlayedAt,
      updatedAt: _parseOptionalDateTime(json['updatedAt']) ?? updatedAt,
    );
    final int maxLine = updated.activeChapter.lines.isEmpty
        ? 0
        : updated.activeChapter.lines.length - 1;
    return updated.copyWith(
        currentLineIndex: updated.currentLineIndex.clamp(0, maxLine));
  }

  static DateTime? _parseOptionalDateTime(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'category': category.name,
        'durationLabel': durationLabel,
        'coverColorValue': coverColorValue,
        'currentChapter': currentChapter,
        'currentLineIndex': currentLineIndex,
        'totalChapters': totalChapters,
        'remainingLabel': remainingLabel,
        'progress': progress,
        'isFavorite': isFavorite,
        'isRecentlyPlayed': isRecentlyPlayed,
        'chapters': chapters.map((c) => c.toJson()).toList(),
      };

  factory AudioBook.fromJson(Map<String, dynamic> json) {
    final int total =
        ((json['totalChapters'] as num?)?.toInt() ?? 1).clamp(1, 10000);
    final int current =
        ((json['currentChapter'] as num?)?.toInt() ?? 1).clamp(1, total);
    final List<AudioChapter> chapters =
        (json['chapters'] as List<dynamic>? ?? const [])
            .map((e) => AudioChapter.fromJson(e as Map<String, dynamic>))
            .toList();
    final AudioBook parsed = AudioBook(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      author: json['author'] as String? ?? '',
      category: AudioCategory.fromName(json['category'] as String?),
      durationLabel: json['durationLabel'] as String? ?? '',
      coverColorValue: (json['coverColorValue'] as num?)?.toInt() ?? 0xFF0B3C8F,
      currentChapter: current,
      currentLineIndex:
          ((json['currentLineIndex'] as num?)?.toInt() ?? 0).clamp(0, 100000),
      totalChapters: total,
      remainingLabel: json['remainingLabel'] as String? ?? '',
      progress: ((json['progress'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      isFavorite: json['isFavorite'] as bool? ?? false,
      isRecentlyPlayed: json['isRecentlyPlayed'] as bool? ?? false,
      chapters: chapters,
    );
    final int maxLine = parsed.activeChapter.lines.isEmpty
        ? 0
        : parsed.activeChapter.lines.length - 1;
    return parsed.copyWith(
        currentLineIndex: parsed.currentLineIndex.clamp(0, maxLine));
  }
}
