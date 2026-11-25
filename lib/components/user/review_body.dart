import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../l10n/l10n_context.dart';
import '../../models/review.dart';
import '../../utils/strings.dart';
import '../feed/feed_markdown.dart';
import 'star_rating.dart';

class ReviewBody extends StatefulWidget {
  const ReviewBody({super.key, required this.review});

  final UserReview review;

  @override
  State<ReviewBody> createState() => _ReviewBodyState();
}

class _ReviewBodyState extends State<ReviewBody> {
  bool _expanded = false;

  Widget _section(ThemeData theme, String label, String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 2),
      MarkdownBody(data: text, styleSheet: feedMarkdownStyleSheet(theme)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final review = widget.review;
    final config = reviewContent[review.type]!;
    final story = config.hasStory && review.story.isUsable
        ? review.story
        : null;
    final notes = review.notes.isUsable ? review.notes : null;
    final hasExtra = story != null || notes != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (review.fields.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final field in config.criteria)
                if (review.fields[field] != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${context.t('feed:criteries.${config.criteriaLabels[field]}')} ',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      StarRating(value: review.fields[field]!, size: 11),
                    ],
                  ),
            ],
          ),
        ],
        if (review.summary.isUsable) ...[
          const SizedBox(height: 10),
          _section(theme, context.t('feed:summary'), review.summary!),
        ],
        if (hasExtra) ...[
          if (_expanded) ...[
            if (story != null) ...[
              const SizedBox(height: 10),
              _section(theme, context.t('feed:story'), story),
            ],
            if (notes != null) ...[
              const SizedBox(height: 10),
              _section(theme, context.t('feed:notes'), notes),
            ],
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(
                _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 16,
              ),
              label: Text(
                context.t(_expanded ? 'common:showLess' : 'common:showMore'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
