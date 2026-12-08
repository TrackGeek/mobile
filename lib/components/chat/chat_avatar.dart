import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../models/chat.dart';
import '../../models/presence.dart';
import '../user/user_widgets.dart';
import 'presence_widgets.dart';

class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.user,
    this.presence,
    this.size = 44,
  });

  final ChatUser? user;
  final PresenceState? presence;
  final double size;

  @override
  Widget build(BuildContext context) {
    final current = user;
    final theme = Theme.of(context);
    final avatar = current == null
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            child: Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserRemove01,
                size: size * 0.45,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        : UserAvatar(
            name: current.name,
            avatarUrl: current.avatarUrl,
            frame: current.avatarFrame,
            size: size,
          );
    if (presence is! VisiblePresence) return avatar;
    final dot = (size * 0.3).clamp(10.0, 18.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 0,
            child: PresenceDot(state: presence, size: dot),
          ),
        ],
      ),
    );
  }
}
