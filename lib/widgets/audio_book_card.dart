import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../data/models/audio_book.dart';

class AudioBookCard extends StatelessWidget {
  const AudioBookCard({
    super.key,
    required this.book,
    required this.onPlay,
    this.onToggleFavorite,
    this.showFavoriteToggle = false,
  });

  final AudioBook book;
  final VoidCallback onPlay;
  final VoidCallback? onToggleFavorite;
  final bool showFavoriteToggle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color surface = scheme.surface;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color mutedColor = scheme.onSurfaceVariant;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? scheme.surfaceContainer : surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outline,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label:
                  '${book.title}, by ${book.author}, ${book.durationLabel}. Play',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                focusColor: primary.withValues(alpha: 0.12),
                onTap: onPlay,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: Color(book.coverColorValue),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                book.title,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: navy,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                book.subtitle,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          child: Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                'Play ›',
                                softWrap: false,
                                style: TextStyle(
                                  color: primary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (showFavoriteToggle && onToggleFavorite != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                tooltip: book.isFavorite
                    ? 'Remove ${book.title} from favorites'
                    : 'Add ${book.title} to favorites',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: onToggleFavorite,
                icon: Icon(
                  book.isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: book.isFavorite
                      ? (isDark ? AppColors.darkRed : AppColors.red)
                      : primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
