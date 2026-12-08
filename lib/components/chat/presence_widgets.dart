import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/l10n_context.dart';
import '../../models/presence.dart';
import '../../styles/tg_theme.dart';

const presenceAwayColor = Color(0xFFEAB308);

Color presenceColor(BuildContext context, PresenceStatus status) =>
    switch (status) {
      PresenceStatus.online => TgStatus.active,
      PresenceStatus.away => presenceAwayColor,
      PresenceStatus.offline => Theme.of(context).colorScheme.outline,
    };

String presenceStatusName(BuildContext context, PresenceStatus status) =>
    context.t(switch (status) {
      PresenceStatus.online => 'chat:statusOnline',
      PresenceStatus.away => 'chat:statusAway',
      PresenceStatus.offline => 'chat:statusOffline',
    });

String? presenceText(BuildContext context, PresenceState? state) {
  if (state is! VisiblePresence) return null;
  switch (state.status) {
    case PresenceStatus.online:
      return context.t('chat:online');
    case PresenceStatus.away:
      return context.t('chat:away');
    case PresenceStatus.offline:
      final lastSeen = state.lastSeenAt;
      if (lastSeen == null) return null;
      final locale = Intl.canonicalizedLocale(L10nScope.of(context).language);
      final time = DateFormat.Hm(locale).format(lastSeen);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final day = DateTime(lastSeen.year, lastSeen.month, lastSeen.day);
      final diff = today.difference(day).inDays;
      if (diff <= 0) return context.t('chat:lastSeen.today', {'time': time});
      if (diff == 1) {
        return context.t('chat:lastSeen.yesterday', {'time': time});
      }
      return context.t('chat:lastSeen.date', {
        'date': DateFormat.yMMMd(locale).format(lastSeen),
        'time': time,
      });
  }
}

class PresenceDot extends StatelessWidget {
  const PresenceDot({super.key, required this.state, this.size = 12});

  final PresenceState? state;
  final double size;

  @override
  Widget build(BuildContext context) {
    final current = state;
    if (current is! VisiblePresence) return const SizedBox.shrink();
    return Semantics(
      label: presenceStatusName(context, current.status),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: presenceColor(context, current.status),
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).scaffoldBackgroundColor,
            width: size / 6,
          ),
        ),
      ),
    );
  }
}

class PresenceLabel extends StatelessWidget {
  const PresenceLabel({super.key, required this.state, this.style});

  final PresenceState? state;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = presenceText(context, state);
    if (text == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final current = state;
    final online =
        current is VisiblePresence && current.status == PresenceStatus.online;
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (style ?? theme.textTheme.bodySmall)?.copyWith(
        color: online ? TgStatus.active : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
