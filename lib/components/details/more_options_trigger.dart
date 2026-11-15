import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../l10n/l10n_context.dart';
import '../../styles/tg_theme.dart';

class MoreOptionsTrigger extends StatelessWidget {
  const MoreOptionsTrigger({super.key, this.status, required this.onPressed});

  final String? status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'Paused' => TgColors.gold,
      'Dropped' => TgColors.destructive,
      'Replaying' || 'Rewatching' || 'Rereading' => TgStatus.info,
      _ => null,
    };
    final theme = Theme.of(context);

    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color ?? theme.colorScheme.onSurfaceVariant,
          backgroundColor: color?.withValues(alpha: 0.1),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: TgRadii.control),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            const HugeIcon(
              icon: HugeIcons.strokeRoundedMoreHorizontal,
              size: 20,
            ),
            Text(context.t('library:moreOptions')),
            if (color != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(TgRadii.xxl),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: '• '),
                      TextSpan(
                        text: context.t('feed:lists.${status!.toLowerCase()}'),
                      ),
                    ],
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
