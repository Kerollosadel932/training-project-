import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/audio_book.dart';
import '../../data/repositories/audio_library_repository.dart';
import '../../services/tts_service.dart';
import '../../widgets/pill_back_button.dart';

class AudioBookPlayerScreen extends StatefulWidget {
  const AudioBookPlayerScreen({
    super.key,
    this.bookId,
    this.autoPlay = true,
  });

  final String? bookId;
  final bool autoPlay;

  @override
  State<AudioBookPlayerScreen> createState() => _AudioBookPlayerScreenState();
}

class _AudioBookPlayerScreenState extends State<AudioBookPlayerScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  bool _initialized = false;
  bool _isThisScreenPlaying = false;
  AudioLibraryRepository? _listenedRepository;
  TtsService? _listenedTts;
  String? _lastResolvedBookId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppServices services = AppScope.of(context);
    if (!identical(services.audioLibraryRepository, _listenedRepository)) {
      _listenedRepository?.removeListener(_onRepositoryChanged);
      _listenedRepository = services.audioLibraryRepository;
      _listenedRepository!.addListener(_onRepositoryChanged);
    }
    if (!identical(services.tts, _listenedTts)) {
      _listenedTts?.state.removeListener(_onPlaybackStateChanged);
      _listenedTts?.currentLineIndex.removeListener(_onLineIndexChanged);
      _listenedTts = services.tts;
      _listenedTts!.state.addListener(_onPlaybackStateChanged);
      _listenedTts!.currentLineIndex.addListener(_onLineIndexChanged);
    }
    _initializePlaybackIfReady();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.inactive &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      return;
    }
    final AudioLibraryRepository? repo = _listenedRepository;
    final String? id = _lastResolvedBookId;
    if (!_isThisScreenPlaying || repo == null || !repo.isReady || id == null) {
      return;
    }
    final AudioBook? book = repo.getById(id);
    if (book != null && _listenedTts != null) {
      unawaited(
        _savePlaybackPosition(
          repo,
          book,
          _listenedTts!.currentLineIndex.value,
          flushImmediately: true,
        ),
      );
    }
  }

  void _initializePlaybackIfReady() {
    final AudioLibraryRepository? repo = _listenedRepository;
    if (_initialized || repo == null || !repo.isReady) return;
    _initialized = true;
    final bool screenReaderActive = MediaQuery.accessibleNavigationOf(context);
    final AudioBook? book = _resolveBook(repo);
    if (book == null) return;
    _lastResolvedBookId = book.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_beginPlayback(book, repo, screenReaderActive));
    });
  }

  Future<void> _beginPlayback(
    AudioBook book,
    AudioLibraryRepository repo,
    bool screenReaderActive,
  ) async {
    try {
      await repo.markPlayed(book.id);
    } catch (_) {
      _showPlaybackError('Playback progress could not be saved.');
    }
    if (!mounted) return;
    final AudioBook? current = repo.isReady ? repo.getById(book.id) : null;
    if (widget.autoPlay && !screenReaderActive && current != null) {
      await _playCurrentChapter(current);
    }
  }

  void _onRepositoryChanged() {
    final AudioLibraryRepository? repo = _listenedRepository;
    if (repo == null || !mounted) return;
    if (!repo.isReady) {
      _initialized = false;
      _lastResolvedBookId = null;
      if (_isThisScreenPlaying) {
        _isThisScreenPlaying = false;
        unawaited(_listenedTts?.stop());
      }
    } else {
      _initializePlaybackIfReady();
    }
    setState(() {});
  }

  void _onLineIndexChanged() {
    final TtsService? tts = _listenedTts;
    final AudioLibraryRepository? repo = _listenedRepository;
    final String? id = _lastResolvedBookId;
    if (!_isThisScreenPlaying ||
        tts == null ||
        repo == null ||
        !repo.isReady ||
        id == null) {
      return;
    }
    final AudioBook? book = repo.getById(id);
    if (book == null) return;
    final int lineIndex = tts.currentLineIndex.value;
    if (lineIndex < 0 || lineIndex == book.currentLineIndex) return;
    unawaited(_savePlaybackPosition(repo, book, lineIndex));
  }

  void _onPlaybackStateChanged() {
    final TtsService? tts = _listenedTts;
    final AudioLibraryRepository? repo = _listenedRepository;
    if (tts == null ||
        repo == null ||
        !_isThisScreenPlaying ||
        tts.state.value != TtsPlaybackState.idle ||
        !repo.isReady ||
        _lastResolvedBookId == null) {
      return;
    }
    final AudioBook? book = repo.getById(_lastResolvedBookId!);
    if (book == null) return;
    _isThisScreenPlaying = false;
    unawaited(
      _savePlaybackPosition(
        repo,
        book,
        tts.currentLineIndex.value,
        flushImmediately: true,
      ),
    );
    if (mounted) setState(() {});
  }

  void _showPlaybackError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listenedRepository?.removeListener(_onRepositoryChanged);
    _listenedTts?.state.removeListener(_onPlaybackStateChanged);
    _listenedTts?.currentLineIndex.removeListener(_onLineIndexChanged);
    _scrollController.dispose();
    super.dispose();
  }

  AudioBook? _resolveBook(AudioLibraryRepository repo) {
    if (!repo.isReady) return null;
    final String? id = widget.bookId;
    if (id != null && id.isNotEmpty) {
      final AudioBook? book = repo.getById(id);
      _lastResolvedBookId = book?.id;
      return book;
    }
    final AudioBook? book = repo.getRecentlyPlayed();
    _lastResolvedBookId = book?.id;
    return book;
  }

  Future<void> _playCurrentChapter(
    AudioBook book, {
    int? startIndex,
  }) async {
    final TtsService tts = AppScope.of(context).tts;
    _isThisScreenPlaying = true;
    try {
      await tts.speakLines(
        book.activeChapter.lines,
        startIndex: startIndex ?? book.currentLineIndex,
      );
    } catch (_) {
      _isThisScreenPlaying = false;
      _showPlaybackError('This chapter could not be played.');
    }
  }

  Future<void> _togglePlayPause(AudioBook book, TtsPlaybackState state) async {
    final TtsService tts = AppScope.of(context).tts;
    if (state == TtsPlaybackState.playing && _isThisScreenPlaying) {
      await tts.pause();
      await _saveCurrentPlaybackPosition(book);
    } else if (state == TtsPlaybackState.paused && _isThisScreenPlaying) {
      await tts.resume();
    } else {
      await _playCurrentChapter(book);
    }
  }

  Future<void> _savePlaybackPosition(
    AudioLibraryRepository repo,
    AudioBook book,
    int lineIndex, {
    bool flushImmediately = false,
  }) async {
    try {
      await repo.savePlaybackPosition(
        book.id,
        lineIndex: lineIndex < 0 ? book.currentLineIndex : lineIndex,
      );
      if (flushImmediately) {
        await repo.flushPendingProgress();
      }
    } catch (_) {
      _showPlaybackError('Playback progress could not be saved.');
    }
  }

  Future<void> _saveCurrentPlaybackPosition(AudioBook book) async {
    final AudioLibraryRepository? repo = _listenedRepository;
    final TtsService? tts = _listenedTts;
    if (repo == null || tts == null || !repo.isReady) return;
    await _savePlaybackPosition(
      repo,
      book,
      tts.currentLineIndex.value,
      flushImmediately: true,
    );
  }

  Future<void> _toggleFavorite(
    AudioLibraryRepository repo,
    String bookId,
  ) async {
    try {
      await repo.toggleFavorite(bookId);
    } catch (_) {
      _showPlaybackError('Favorite could not be saved. Please try again.');
    }
  }

  Future<void> _stopPlayback() async {
    final TtsService tts = _listenedTts ?? AppScope.of(context).tts;
    final AudioLibraryRepository? repo = _listenedRepository;
    final String? id = _lastResolvedBookId;
    if (repo != null && repo.isReady && id != null) {
      final AudioBook? book = repo.getById(id);
      if (book != null) await _saveCurrentPlaybackPosition(book);
    }
    _isThisScreenPlaying = false;
    await tts.stop();
  }

  Future<void> _changeChapter(
    AudioLibraryRepository repo,
    AudioBook book,
    int delta,
  ) async {
    final int nextChapter =
        (book.currentChapter + delta).clamp(1, book.totalChapters);
    if (nextChapter == book.currentChapter) return;
    _isThisScreenPlaying = false;
    await (_listenedTts ?? AppScope.of(context).tts).stop();
    try {
      await repo.updateChapterProgress(book.id, chapter: nextChapter);
    } catch (_) {
      _showPlaybackError(
          'Chapter progress could not be saved. Please try again.');
      return;
    }
    if (!mounted) return;
    final AudioBook? updated = repo.getById(book.id);
    if (updated != null && !MediaQuery.accessibleNavigationOf(context)) {
      await _playCurrentChapter(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final AudioLibraryRepository repo = services.audioLibraryRepository;
    final TtsService tts = services.tts;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final Color surface = scheme.surface;
    final bool isDark = theme.brightness == Brightness.dark;
    final bool highContrast =
        isDark ? surface == AppColors.black : navy == AppColors.black;
    final Color mutedColor = scheme.onSurfaceVariant;
    final Color headerFill = isDark ? AppColors.darkPrimaryContainer : primary;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _isThisScreenPlaying) {
          final String? id = _lastResolvedBookId;
          final AudioBook? book =
              repo.isReady && id != null ? repo.getById(id) : null;
          _isThisScreenPlaying = false;
          if (book != null) {
            unawaited(
              _savePlaybackPosition(
                repo,
                book,
                tts.currentLineIndex.value,
                flushImmediately: true,
              ),
            );
          }
          unawaited(tts.stop());
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
              child: ListenableBuilder(
                listenable: repo,
                builder: (context, _) {
                  if (!repo.isReady) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PillBackButton(),
                          const SizedBox(height: 24),
                          if (repo.lastError == null)
                            const Center(child: CircularProgressIndicator())
                          else
                            Text(
                              'Audio library could not be loaded. Please sign in again or try later.',
                              style: TextStyle(color: scheme.error),
                            ),
                        ],
                      ),
                    );
                  }
                  final AudioBook? book = _resolveBook(repo);
                  if (book == null) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PillBackButton(),
                          const SizedBox(height: 24),
                          Text(
                            'Audiobook not found.',
                            style: TextStyle(fontSize: 18, color: navy),
                          ),
                        ],
                      ),
                    );
                  }

                  final AudioChapter chapter = book.activeChapter;

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: PillBackButton(
                            onPressed: () async {
                              await _stopPlayback();
                              if (!context.mounted) return;
                              Navigator.maybePop(context);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: headerFill,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ExcludeSemantics(
                                    child: Container(
                                      width: 56,
                                      height: 56,
                                      decoration: BoxDecoration(
                                        color: Color(book.coverColorValue),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: AppColors.white
                                              .withValues(alpha: 0.45),
                                          width: 1.5,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.headphones,
                                        color: AppColors.white,
                                        size: 28,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Semantics(
                                          header: true,
                                          child: Text(
                                            book.title,
                                            style: const TextStyle(
                                              color: AppColors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${book.author} · ${book.category.label}',
                                          style: TextStyle(
                                            color: AppColors.white
                                                .withValues(alpha: 0.92),
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: book.isFavorite
                                        ? 'Remove from favorites'
                                        : 'Add to favorites',
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    onPressed: () =>
                                        _toggleFavorite(repo, book.id),
                                    icon: Icon(
                                      book.isFavorite
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      color: book.isFavorite
                                          ? AppColors.yellow
                                          : AppColors.white,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Semantics(
                                header: true,
                                child: Text(
                                  'Chapter ${book.currentChapter} of ${book.totalChapters} · ${chapter.title}',
                                  style: const TextStyle(
                                    color: AppColors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color:
                                        AppColors.white.withValues(alpha: 0.65),
                                    width: 1,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: book.progress,
                                    semanticsLabel: 'Book progress',
                                    minHeight: 7,
                                    backgroundColor: const Color(0xFF061B44),
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                      AppColors.yellow,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Semantics(
                          container: true,
                          liveRegion: true,
                          child: ValueListenableBuilder<TtsPlaybackState>(
                            valueListenable: tts.state,
                            builder: (context, playbackState, _) {
                              final String statusLabel =
                                  switch (playbackState) {
                                TtsPlaybackState.playing => 'Playing chapter',
                                TtsPlaybackState.paused => 'Paused',
                                TtsPlaybackState.stopped => 'Stopped',
                                TtsPlaybackState.idle => 'Ready to listen',
                              };
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: scheme.outline,
                                    width: 1.4,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ExcludeSemantics(
                                      child: Icon(
                                        Icons.volume_up,
                                        color: primary,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        statusLabel,
                                        style: TextStyle(
                                          color: navy,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      chapter.durationLabel,
                                      style: TextStyle(
                                        color: mutedColor,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Semantics(
                          container: true,
                          label: 'Chapter transcript',
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: 160,
                              maxHeight: 260,
                            ),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? scheme.surfaceContainer : surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: scheme.outline,
                                width: 1.5,
                              ),
                            ),
                            child: ValueListenableBuilder<int>(
                              valueListenable: tts.currentLineIndex,
                              builder: (context, activeIndex, _) {
                                return Scrollbar(
                                  controller: _scrollController,
                                  thumbVisibility: true,
                                  child: ListView.separated(
                                    controller: _scrollController,
                                    shrinkWrap: true,
                                    itemCount: chapter.lines.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (context, index) {
                                      final bool active =
                                          _isThisScreenPlaying &&
                                              index == activeIndex;
                                      return Semantics(
                                        button: true,
                                        selected: active,
                                        label:
                                            '${chapter.lines[index]}. Play from line ${index + 1}',
                                        excludeSemantics: true,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          focusColor:
                                              primary.withValues(alpha: 0.14),
                                          onTap: () => _playCurrentChapter(
                                            book,
                                            startIndex: index,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            decoration: active
                                                ? BoxDecoration(
                                                    color: isDark
                                                        ? AppColors
                                                            .darkHighlightYellow
                                                        : AppColors
                                                            .highlightYellow,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    border: Border.all(
                                                      color: highContrast
                                                          ? navy
                                                          : AppColors.yellow,
                                                      width: 1.4,
                                                    ),
                                                  )
                                                : null,
                                            child: Text(
                                              chapter.lines[index],
                                              style: TextStyle(
                                                fontSize: 17,
                                                fontWeight: active
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: navy,
                                                height: 1.4,
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        ValueListenableBuilder<TtsPlaybackState>(
                          valueListenable: tts.state,
                          builder: (context, playbackState, _) {
                            final bool isPlaying =
                                playbackState == TtsPlaybackState.playing &&
                                    _isThisScreenPlaying;
                            final bool isPaused =
                                playbackState == TtsPlaybackState.paused &&
                                    _isThisScreenPlaying;
                            final bool canStop = isPlaying || isPaused;
                            final bool hasPrev = book.currentChapter > 1;
                            final bool hasNext =
                                book.currentChapter < book.totalChapters;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () =>
                                      _togglePlayPause(book, playbackState),
                                  icon: Icon(
                                    isPlaying ? Icons.pause : Icons.play_arrow,
                                    color: onPrimary,
                                  ),
                                  label: Text(
                                    isPlaying
                                        ? 'Pause'
                                        : (isPaused
                                            ? 'Resume'
                                            : 'Play Chapter'),
                                    style: TextStyle(
                                      color: onPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primary,
                                    foregroundColor: onPrimary,
                                    minimumSize: const Size.fromHeight(52),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: Semantics(
                                          button: true,
                                          label: 'Previous chapter',
                                          excludeSemantics: true,
                                          child: OutlinedButton.icon(
                                            onPressed: hasPrev
                                                ? () => _changeChapter(
                                                      repo,
                                                      book,
                                                      -1,
                                                    )
                                                : null,
                                            icon: Icon(
                                              Icons.skip_previous,
                                              color: hasPrev
                                                  ? primary
                                                  : mutedColor,
                                            ),
                                            label: Text(
                                              'Prev',
                                              style: TextStyle(
                                                color:
                                                    hasPrev ? navy : mutedColor,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              backgroundColor: surface,
                                              minimumSize: const Size(48, 48),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 10,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              side: BorderSide(
                                                color: hasPrev
                                                    ? primary
                                                    : scheme.outline,
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Semantics(
                                          button: true,
                                          label: 'Stop playback',
                                          excludeSemantics: true,
                                          child: OutlinedButton.icon(
                                            onPressed:
                                                canStop ? _stopPlayback : null,
                                            icon: Icon(
                                              Icons.stop,
                                              color: canStop
                                                  ? primary
                                                  : mutedColor,
                                            ),
                                            label: Text(
                                              'Stop',
                                              style: TextStyle(
                                                color:
                                                    canStop ? navy : mutedColor,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              backgroundColor: surface,
                                              minimumSize: const Size(48, 48),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 10,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              side: BorderSide(
                                                color: canStop
                                                    ? primary
                                                    : scheme.outline,
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Semantics(
                                          button: true,
                                          label: 'Next chapter',
                                          excludeSemantics: true,
                                          child: OutlinedButton.icon(
                                            onPressed: hasNext
                                                ? () => _changeChapter(
                                                      repo,
                                                      book,
                                                      1,
                                                    )
                                                : null,
                                            icon: Icon(
                                              Icons.skip_next,
                                              color: hasNext
                                                  ? primary
                                                  : mutedColor,
                                            ),
                                            label: Text(
                                              'Next',
                                              style: TextStyle(
                                                color:
                                                    hasNext ? navy : mutedColor,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              backgroundColor: surface,
                                              minimumSize: const Size(48, 48),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 10,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              side: BorderSide(
                                                color: hasNext
                                                    ? primary
                                                    : scheme.outline,
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
