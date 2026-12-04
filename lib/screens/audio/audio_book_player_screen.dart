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

class _AudioBookPlayerScreenState extends State<AudioBookPlayerScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _initialized = false;
  bool _isThisScreenPlaying = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final bool screenReaderActive = MediaQuery.accessibleNavigationOf(context);
    final AudioLibraryRepository repo =
        AppScope.of(context).audioLibraryRepository;
    final AudioBook? book = _resolveBook(repo);
    if (book != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        repo.markPlayed(book.id);
        if (widget.autoPlay && !screenReaderActive) {
          _playCurrentChapter(book);
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  AudioBook? _resolveBook(AudioLibraryRepository repo) {
    final String? id = widget.bookId;
    if (id != null && id.isNotEmpty) {
      return repo.getById(id);
    }
    return repo.getRecentlyPlayed();
  }

  Future<void> _playCurrentChapter(
    AudioBook book, {
    int startIndex = 0,
  }) async {
    final TtsService tts = AppScope.of(context).tts;
    _isThisScreenPlaying = true;
    await tts.speakLines(book.activeChapter.lines, startIndex: startIndex);
  }

  Future<void> _togglePlayPause(AudioBook book, TtsPlaybackState state) async {
    final TtsService tts = AppScope.of(context).tts;
    if (state == TtsPlaybackState.playing && _isThisScreenPlaying) {
      await tts.pause();
    } else if (state == TtsPlaybackState.paused && _isThisScreenPlaying) {
      await tts.resume();
    } else {
      await _playCurrentChapter(book);
    }
  }

  Future<void> _stopPlayback() async {
    _isThisScreenPlaying = false;
    await AppScope.of(context).tts.stop();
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
    repo.updateChapterProgress(book.id, chapter: nextChapter);
    await AppScope.of(context).tts.stop();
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
    final Color headerFill =
        isDark ? AppColors.darkPrimaryContainer : primary;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _isThisScreenPlaying) {
          tts.stop();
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
                            onPressed: () {
                              unawaited(_stopPlayback());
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
                                        repo.toggleFavorite(book.id),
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
                                              minimumSize:
                                                  const Size(48, 48),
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
                                              minimumSize:
                                                  const Size(48, 48),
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
                                              minimumSize:
                                                  const Size(48, 48),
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
