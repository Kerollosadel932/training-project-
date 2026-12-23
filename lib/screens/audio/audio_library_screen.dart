import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/audio_book.dart';
import '../../data/repositories/audio_library_repository.dart';
import '../../services/tts_service.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/audio_book_card.dart';
import '../../widgets/pill_back_button.dart';
import 'audio_browse_screen.dart';

class AudioLibraryScreen extends StatefulWidget {
  const AudioLibraryScreen({super.key});

  @override
  State<AudioLibraryScreen> createState() => _AudioLibraryScreenState();
}

class _AudioLibraryScreenState extends State<AudioLibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  AudioCategory? _selectedCategory;
  String _query = '';
  bool _speakingSummary = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _speakLibraryOrResults(AudioLibraryRepository repo) async {
    final TtsService tts = AppScope.of(context).tts;
    if (_speakingSummary && tts.state.value == TtsPlaybackState.playing) {
      await tts.stop();
      if (mounted) setState(() => _speakingSummary = false);
      return;
    }

    final bool hasFilter =
        _query.trim().isNotEmpty || _selectedCategory != null;
    final List<String> lines = [];
    if (hasFilter) {
      final List<AudioBook> matches = repo.search(
        query: _query,
        category: _selectedCategory,
      );
      final String scope = _selectedCategory?.label ?? 'your search';
      if (matches.isEmpty) {
        lines.add('No books found for $scope.');
      } else {
        lines.add(
          'Found ${matches.length} ${matches.length == 1 ? 'book' : 'books'} in $scope.',
        );
        for (final AudioBook book in matches) {
          lines.add('${book.title}, by ${book.author}, ${book.durationLabel}.');
        }
      }
    } else {
      final AudioBook? recent = repo.getRecentlyPlayed();
      final List<AudioBook> favorites = repo.getFavorites();
      lines.add('Audio Library.');
      if (recent != null) {
        lines.add(
          'Recently played: ${recent.title}, Chapter ${recent.currentChapter} of ${recent.totalChapters}, ${recent.remainingLabel}.',
        );
      }
      lines.add(
        'Categories: Novels, Health and Wellness, Learning, News and Stories.',
      );
      if (favorites.isNotEmpty) {
        lines.add(
          'Favorites: ${favorites.map((b) => '${b.title} by ${b.author}').join(', ')}.',
        );
      }
    }

    setState(() => _speakingSummary = true);
    await tts.speakLines(lines);
    if (mounted) setState(() => _speakingSummary = false);
  }

  void _openBookPlayer(AudioBook book) {
    if (_speakingSummary) {
      _speakingSummary = false;
      unawaited(AppScope.of(context).tts.stop());
    }
    Navigator.pushNamed(
      context,
      AppRoutes.audioPlayer,
      arguments: book.id,
    );
  }

  Future<void> _toggleFavorite(
    AudioLibraryRepository repository,
    String bookId,
  ) async {
    try {
      await repository.toggleFavorite(bookId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
              content: Text('Favorite could not be saved. Please try again.')),
        );
    }
  }

  void _openBrowseScreen({
    AudioCategory? category,
    bool favoritesOnly = false,
  }) {
    Navigator.pushNamed(
      context,
      AppRoutes.audioBrowse,
      arguments: AudioBrowseArgs(
        initialCategory: category,
        favoritesOnly: favoritesOnly,
      ),
    );
  }

  void _toggleCategory(AudioCategory category) {
    setState(() {
      _selectedCategory = _selectedCategory == category ? null : category;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AudioLibraryRepository repo =
        AppScope.of(context).audioLibraryRepository;
    final TtsService tts = AppScope.of(context).tts;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final Color surface = scheme.surface;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color mutedColor = scheme.onSurfaceVariant;
    final Color primaryFill = isDark ? AppColors.darkPrimaryContainer : primary;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _speakingSummary) {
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
                  if (!repo.isReady) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: repo.lastError == null
                            ? const CircularProgressIndicator()
                            : const Text(
                                'Audio library could not be loaded. Please sign in again or try later.',
                                textAlign: TextAlign.center,
                              ),
                      ),
                    );
                  }
                  final AudioBook? recent = repo.getRecentlyPlayed();
                  final List<AudioBook> favorites = repo.getFavorites();
                  final bool isFiltering =
                      _query.trim().isNotEmpty || _selectedCategory != null;
                  final List<AudioBook> filteredBooks = isFiltering
                      ? repo.search(
                          query: _query,
                          category: _selectedCategory,
                        )
                      : const [];

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: PillBackButton(
                            onPressed: () {
                              if (_speakingSummary) {
                                _speakingSummary = false;
                                unawaited(tts.stop());
                              }
                              Navigator.maybePop(context);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Semantics(
                          header: true,
                          child: Text(
                            AppStrings.audioLibrary,
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: navy,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Semantics(
                          container: true,
                          child: Text(
                            AppStrings.audioSampleNotice,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: mutedColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Semantics(
                                textField: true,
                                label: 'Search books or authors',
                                child: TextField(
                                  controller: _searchController,
                                  onChanged: (value) =>
                                      setState(() => _query = value),
                                  textInputAction: TextInputAction.search,
                                  decoration: InputDecoration(
                                    hintText: 'Search books or authors',
                                    hintStyle: TextStyle(
                                      color: mutedColor,
                                      fontSize: 14.5,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.search,
                                      color: navy,
                                      size: 22,
                                    ),
                                    suffixIcon: _query.isNotEmpty
                                        ? IconButton(
                                            tooltip: 'Clear search',
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() => _query = '');
                                            },
                                            icon: Icon(
                                              Icons.clear,
                                              color: navy,
                                              size: 20,
                                            ),
                                          )
                                        : null,
                                    filled: true,
                                    fillColor: surface,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(26),
                                      borderSide: BorderSide(
                                        color: navy,
                                        width: 1.5,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(26),
                                      borderSide: BorderSide(
                                        color: navy,
                                        width: 1.5,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(26),
                                      borderSide: BorderSide(
                                        color: primary,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ValueListenableBuilder<TtsPlaybackState>(
                              valueListenable: tts.state,
                              builder: (context, playbackState, _) {
                                final bool isSpeaking = _speakingSummary &&
                                    playbackState == TtsPlaybackState.playing;
                                return Semantics(
                                  button: true,
                                  label: isSpeaking
                                      ? 'Stop speaking library overview'
                                      : 'Speak library overview',
                                  excludeSemantics: true,
                                  child: ElevatedButton(
                                    onPressed: () =>
                                        _speakLibraryOrResults(repo),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primary,
                                      foregroundColor: onPrimary,
                                      minimumSize: const Size(82, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: Text(
                                      isSpeaking ? 'Stop' : 'Speak',
                                      style: TextStyle(
                                        color: onPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        if (recent != null) ...[
                          const SizedBox(height: 16),
                          _RecentlyPlayedCard(
                            book: recent,
                            primary: primaryFill,
                            navy: navy,
                            surface: surface,
                            onResume: () => _openBookPlayer(recent),
                          ),
                        ],
                        const SizedBox(height: 18),
                        _SectionHeader(
                          title: 'Categories',
                          navy: navy,
                          primary: primary,
                          onSeeAll: () => _openBrowseScreen(),
                        ),
                        const SizedBox(height: 10),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _CategoryPill(
                                  label: AudioCategory.novels.label,
                                  selected:
                                      _selectedCategory == AudioCategory.novels,
                                  primary: primary,
                                  onPrimary: onPrimary,
                                  navy: navy,
                                  surface: surface,
                                  onTap: () =>
                                      _toggleCategory(AudioCategory.novels),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _CategoryPill(
                                  label: AudioCategory.healthWellness.label,
                                  selected: _selectedCategory ==
                                      AudioCategory.healthWellness,
                                  primary: primary,
                                  onPrimary: onPrimary,
                                  navy: navy,
                                  surface: surface,
                                  onTap: () => _toggleCategory(
                                    AudioCategory.healthWellness,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _CategoryPill(
                                  label: AudioCategory.learning.label,
                                  selected: _selectedCategory ==
                                      AudioCategory.learning,
                                  primary: primary,
                                  onPrimary: onPrimary,
                                  navy: navy,
                                  surface: surface,
                                  onTap: () =>
                                      _toggleCategory(AudioCategory.learning),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _CategoryPill(
                                  label: AudioCategory.newsStories.label,
                                  selected: _selectedCategory ==
                                      AudioCategory.newsStories,
                                  primary: primary,
                                  onPrimary: onPrimary,
                                  navy: navy,
                                  surface: surface,
                                  onTap: () => _toggleCategory(
                                    AudioCategory.newsStories,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isFiltering) ...[
                          const SizedBox(height: 18),
                          Semantics(
                            container: true,
                            liveRegion: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Semantics(
                                        header: true,
                                        child: Text(
                                          _selectedCategory != null
                                              ? '${_selectedCategory!.label} (${filteredBooks.length})'
                                              : 'Results (${filteredBooks.length})',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: navy,
                                          ),
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {
                                          _query = '';
                                          _selectedCategory = null;
                                        });
                                      },
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                      ),
                                      child: Text(
                                        'Clear',
                                        style: TextStyle(
                                          color: primary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (filteredBooks.isEmpty)
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainer,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: scheme.outline,
                                      ),
                                    ),
                                    child: Text(
                                      'No books found matching your search.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: mutedColor,
                                        fontSize: 14,
                                      ),
                                    ),
                                  )
                                else
                                  ...filteredBooks.map(
                                    (book) => AudioBookCard(
                                      book: book,
                                      showFavoriteToggle: true,
                                      onToggleFavorite: () =>
                                          _toggleFavorite(repo, book.id),
                                      onPlay: () => _openBookPlayer(book),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        _SectionHeader(
                          title: 'Favorites',
                          leadingIcon: Icons.favorite,
                          leadingIconColor:
                              isDark ? AppColors.darkRed : AppColors.red,
                          navy: navy,
                          primary: primary,
                          onSeeAll: () =>
                              _openBrowseScreen(favoritesOnly: true),
                        ),
                        const SizedBox(height: 10),
                        if (favorites.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: scheme.outline,
                              ),
                            ),
                            child: Text(
                              'No favorite books yet. Tap Browse all books to save favorites.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: mutedColor,
                                fontSize: 14,
                              ),
                            ),
                          )
                        else
                          ...favorites.map(
                            (book) => AudioBookCard(
                              book: book,
                              onPlay: () => _openBookPlayer(book),
                            ),
                          ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () => _openBrowseScreen(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: onPrimary,
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            'Browse all books',
                            style: TextStyle(
                              color: onPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        bottomNavigationBar: const AppNavBar(),
      ),
    );
  }
}

class _RecentlyPlayedCard extends StatelessWidget {
  const _RecentlyPlayedCard({
    required this.book,
    required this.primary,
    required this.navy,
    required this.surface,
    required this.onResume,
  });

  final AudioBook book;
  final Color primary;
  final Color navy;
  final Color surface;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          'Recently played: ${book.title}, ${book.chapterProgressLabel}. Resume',
      excludeSemantics: true,
      child: Material(
        color: primary,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          focusColor: AppColors.white.withValues(alpha: 0.2),
          onTap: onResume,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recently played',
                        style: TextStyle(
                          color: AppColors.white.withValues(alpha: 0.92),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.title,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.chapterProgressLabel,
                        style: TextStyle(
                          color: AppColors.white.withValues(alpha: 0.95),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.white.withValues(alpha: 0.65),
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
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.yellow,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_arrow, color: navy, size: 22),
                      const SizedBox(width: 4),
                      Text(
                        'Resume',
                        style: TextStyle(
                          color: navy,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.navy,
    required this.primary,
    required this.onSeeAll,
    this.leadingIcon,
    this.leadingIconColor,
  });

  final String title;
  final Color navy;
  final Color primary;
  final VoidCallback onSeeAll;
  final IconData? leadingIcon;
  final Color? leadingIconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (leadingIcon != null) ...[
          ExcludeSemantics(
            child: Icon(
              leadingIcon,
              color: leadingIconColor ?? navy,
              size: 20,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: navy,
              ),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'See all $title',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            focusColor: primary.withValues(alpha: 0.12),
            onTap: onSeeAll,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    'See all ›',
                    softWrap: false,
                    style: TextStyle(
                      color: primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.primary,
    required this.onPrimary,
    required this.navy,
    required this.surface,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color primary;
  final Color onPrimary;
  final Color navy;
  final Color surface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: selected ? primary : surface,
          foregroundColor: selected ? onPrimary : navy,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: const StadiumBorder(),
          side: BorderSide(color: primary, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 16, color: onPrimary),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? onPrimary : navy,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
