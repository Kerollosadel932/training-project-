import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/audio_book.dart';
import '../../data/repositories/audio_library_repository.dart';
import '../../widgets/audio_book_card.dart';
import '../../widgets/pill_back_button.dart';

class AudioBrowseArgs {
  const AudioBrowseArgs({
    this.initialCategory,
    this.favoritesOnly = false,
  });

  final AudioCategory? initialCategory;
  final bool favoritesOnly;
}

class AudioBrowseScreen extends StatefulWidget {
  const AudioBrowseScreen({
    super.key,
    this.args,
  });

  final AudioBrowseArgs? args;

  @override
  State<AudioBrowseScreen> createState() => _AudioBrowseScreenState();
}

class _AudioBrowseScreenState extends State<AudioBrowseScreen> {
  final TextEditingController _searchController = TextEditingController();
  late AudioCategory? _selectedCategory = widget.args?.initialCategory;
  late bool _favoritesOnly = widget.args?.favoritesOnly ?? false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openBook(AudioBook book) {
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

  @override
  Widget build(BuildContext context) {
    final AudioLibraryRepository repo =
        AppScope.of(context).audioLibraryRepository;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final Color surface = scheme.surface;
    final Color mutedColor = scheme.onSurfaceVariant;

    final String title = _favoritesOnly
        ? 'Favorites'
        : (_selectedCategory?.label ?? 'All Books');

    return Scaffold(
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
                final List<AudioBook> books = repo.search(
                  query: _query,
                  category: _selectedCategory,
                  favoritesOnly: _favoritesOnly,
                );

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: PillBackButton(),
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(
                          '${books.length} ${books.length == 1 ? 'book' : 'books'} available',
                          style: TextStyle(
                            fontSize: 14,
                            color: mutedColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Semantics(
                        textField: true,
                        label: 'Search books or authors',
                        child: TextField(
                          controller: _searchController,
                          onChanged: (value) => setState(() => _query = value),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search books or authors',
                            hintStyle: TextStyle(
                              color: mutedColor,
                              fontSize: 15,
                            ),
                            prefixIcon: Icon(Icons.search, color: navy),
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
                                    icon: Icon(Icons.clear, color: navy),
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
                              borderSide: BorderSide(color: navy, width: 1.5),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: BorderSide(color: navy, width: 1.5),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: BorderSide(color: primary, width: 2),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _FilterChipButton(
                            label: 'All',
                            selected:
                                !_favoritesOnly && _selectedCategory == null,
                            primary: primary,
                            onPrimary: onPrimary,
                            navy: navy,
                            surface: surface,
                            onTap: () => setState(() {
                              _favoritesOnly = false;
                              _selectedCategory = null;
                            }),
                          ),
                          _FilterChipButton(
                            label: 'Favorites',
                            selected: _favoritesOnly,
                            primary: primary,
                            onPrimary: onPrimary,
                            navy: navy,
                            surface: surface,
                            onTap: () => setState(() {
                              _favoritesOnly = !_favoritesOnly;
                            }),
                          ),
                          ...AudioCategory.values.map(
                            (category) => _FilterChipButton(
                              label: category.label,
                              selected: _selectedCategory == category,
                              primary: primary,
                              onPrimary: onPrimary,
                              navy: navy,
                              surface: surface,
                              onTap: () => setState(() {
                                _selectedCategory =
                                    _selectedCategory == category
                                        ? null
                                        : category;
                              }),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (books.isEmpty)
                        Semantics(
                          container: true,
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: scheme.outline,
                              ),
                            ),
                            child: Text(
                              'No books matched your filter. Try clearing the search or choosing another category.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: mutedColor,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        )
                      else
                        ...books.map(
                          (book) => AudioBookCard(
                            book: book,
                            showFavoriteToggle: true,
                            onToggleFavorite: () =>
                                _toggleFavorite(repo, book.id),
                            onPlay: () => _openBook(book),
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
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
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
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: const StadiumBorder(),
          side: BorderSide(color: primary, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 16, color: onPrimary),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? onPrimary : navy,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
