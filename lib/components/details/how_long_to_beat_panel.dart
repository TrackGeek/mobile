import 'package:flutter/material.dart';

import '../../l10n/l10n_context.dart';
import '../../models/game_detail.dart';
import '../../utils/numbers.dart';

class HowLongToBeatPanel extends StatelessWidget {
  const HowLongToBeatPanel({
    super.key,
    required this.data,
    required this.onOpen,
  });

  final HowLongToBeatData data;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final rows = [
      (key: 'feed:completionStatus.mainStory', hours: data.mainStory),
      (
        key: 'feed:completionStatus.mainStoryPlusExtras',
        hours: data.mainStoryWithExtras,
      ),
      (key: 'missions:names.complete_50_games', hours: data.completionist),
    ];
    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onOpen,
              child: Text(
                'HowLongToBeat',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final row in rows)
              if (row.hours != null && row.hours! > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Expanded(child: Text(context.t(row.key))),
                      const SizedBox(width: 12),
                      Text(
                        context.t('common:hourCount', {
                          'count': row.hours!.roundedToHalf,
                          'formattedCount': row.hours!.humanizedHalfHours(),
                        }),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
