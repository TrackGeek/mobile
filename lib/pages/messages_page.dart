import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../app/scrollable_tab.dart';
import '../components/chat/chat_avatar.dart';
import '../components/chat/message_bubble.dart';
import '../components/layout/bottom_padding.dart';
import '../components/layout/content_frame.dart';
import '../components/layout/edgy.dart';
import '../components/layout/tg_refresh_indicator.dart';
import '../controllers/chat_controller.dart';
import '../l10n/l10n_context.dart';
import '../models/chat.dart';
import '../models/presence.dart';
import '../services/report_service.dart';
import '../styles/tg_layout.dart';
import '../utils/dates.dart';
import '../utils/numbers.dart';
import 'chat_thread_page.dart';
import 'new_message_page.dart';

class MessagesPage extends StatefulWidget {
  const MessagesPage({
    super.key,
    required this.chat,
    required this.reports,
    this.onOpenUser,
  });

  final ChatController chat;
  final ReportService reports;
  final ValueChanged<String>? onOpenUser;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> implements ScrollableTab {
  final _scroll = ScrollController();
  List<ChatFriend> _friends = const [];
  Set<String> _watched = const {};

  ChatController get _chat => widget.chat;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _chat.addListener(_syncWatch);
    unawaited(_loadFriends());
    if (!_chat.loaded && !_chat.loading) unawaited(_chat.load());
  }

  @override
  void dispose() {
    _chat.removeListener(_syncWatch);
    _chat.presence.unwatch(_watched);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void scrollToTop() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await _chat.service.friends();
      if (!mounted) return;
      for (final friend in friends) {
        _chat.presence.seed(friend.user.id, friend.presence);
      }
      setState(() => _friends = friends);
      _syncWatch();
    } catch (_) {}
  }

  Future<void> _refresh() => Future.wait([_chat.load(), _loadFriends()]);

  void _syncWatch() {
    final next = {
      for (final friend in _friends) friend.user.id,
      for (final conversation in _chat.conversations)
        ?conversation.otherUser?.id,
    };
    final added = next.difference(_watched);
    final removed = _watched.difference(next);
    if (added.isEmpty && removed.isEmpty) return;
    _chat.presence
      ..watch(added)
      ..unwatch(removed);
    _watched = next;
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      unawaited(_chat.loadMore());
    }
  }

  PresenceState _presenceOf(String userId, PresenceState fallback) =>
      _chat.presence.of(userId) ?? fallback;

  void _open(ChatConversation conversation) => openChatThread(
    context,
    chat: _chat,
    reports: widget.reports,
    conversationId: conversation.id,
    onOpenUser: widget.onOpenUser,
  );

  void _startWith(String userId) => startChatWith(
    context,
    chat: _chat,
    reports: widget.reports,
    userId: userId,
    onOpenUser: widget.onOpenUser,
  );

  void _openNewMessage() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/messages/new'),
        builder: (_) => NewMessagePage(
          chat: _chat,
          reports: widget.reports,
          onOpenUser: widget.onOpenUser,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PrimaryScrollController(
      controller: _scroll,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.t('chat:title')),
          actions: [
            IconButton(
              tooltip: context.t('chat:newMessage'),
              onPressed: _openNewMessage,
              icon: const HugeIcon(icon: HugeIcons.strokeRoundedPencilEdit02),
            ),
          ],
        ),
        body: ContentFrame(
          maxWidth: TgLayout.readingWidth,
          child: ListenableBuilder(
            listenable: Listenable.merge([_chat, _chat.presence]),
            builder: (context, _) => TgRefreshIndicator(
              onRefresh: _refresh,
              child: _buildList(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    final theme = Theme.of(context);
    final online = [
      for (final friend in _friends)
        if (_presenceOf(friend.user.id, friend.presence).isAvailable) friend,
    ];
    online.sort((a, b) {
      final rank =
          _rank(_presenceOf(a.user.id, a.presence)) -
          _rank(_presenceOf(b.user.id, b.presence));
      return rank != 0 ? rank : a.user.name.compareTo(b.user.name);
    });
    final conversations = _chat.conversations;

    final header = <Widget>[
      if (online.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            context.t('chat:statusOnline'),
            style: theme.textTheme.titleSmall,
          ),
        ),
        SizedBox(
          height: 92,
          child: Edgy(
            axis: .horizontal,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: online.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final friend = online[index];
                return _OnlineFriend(
                  friend: friend,
                  presence: _presenceOf(friend.user.id, friend.presence),
                  onTap: () => _startWith(friend.user.id),
                );
              },
            ),
          ),
        ),
        const Divider(height: 1),
      ],
    ];

    Widget fill(Widget child) => ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        ...header,
        SizedBox(height: 320, child: Center(child: child)),
      ],
    );

    if (_chat.loading && !_chat.loaded) {
      return fill(const CircularProgressIndicator());
    }
    if (_chat.error && conversations.isEmpty) {
      return fill(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const HugeIcon(icon: HugeIcons.strokeRoundedAlertCircle, size: 40),
            const SizedBox(height: 12),
            Text(
              context.t('common:somethingWentWrong'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: _refresh,
              child: Text(context.t('common:tryAgain')),
            ),
          ],
        ),
      );
    }
    if (conversations.isEmpty) {
      return fill(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const HugeIcon(icon: HugeIcons.strokeRoundedMessage01, size: 40),
              const SizedBox(height: 12),
              Text(
                context.t('chat:emptyConversations.title'),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                context.t('chat:emptyConversations.description'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: _openNewMessage,
                child: Text(context.t('chat:newMessage')),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: BottomPadding.of(context, minimum: 24)),
      itemCount:
          header.length + conversations.length + (_chat.loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < header.length) return header[index];
        final position = index - header.length;
        if (position >= conversations.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final conversation = conversations[position];
        final user = conversation.otherUser;
        return _ConversationTile(
          conversation: conversation,
          presence: user == null
              ? null
              : _presenceOf(user.id, conversation.otherUserPresence),
          typing: _chat.isTyping(conversation.id),
          currentUserId: _chat.currentUserId,
          onTap: () => _open(conversation),
        );
      },
    );
  }

  static int _rank(PresenceState state) => switch (state) {
    VisiblePresence(status: PresenceStatus.online) => 0,
    VisiblePresence(status: PresenceStatus.away) => 1,
    _ => 2,
  };
}

class _OnlineFriend extends StatelessWidget {
  const _OnlineFriend({
    required this.friend,
    required this.presence,
    required this.onTap,
  });

  final ChatFriend friend;
  final PresenceState presence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final user = friend.user;
    final name = user.name.trim().isEmpty ? user.username : user.name.trim();
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              ChatAvatar(user: user, presence: presence, size: 56),
              const SizedBox(height: 6),
              Text(
                name.split(' ').first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.presence,
    required this.typing,
    required this.currentUserId,
    required this.onTap,
  });

  final ChatConversation conversation;
  final PresenceState? presence;
  final bool typing;
  final String? currentUserId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = conversation.otherUser;
    final last = conversation.lastMessage;
    final unread = conversation.unreadCount;
    final name = user == null
        ? context.t('chat:deletedUser')
        : (user.name.trim().isEmpty ? user.username : user.name.trim());
    String preview = '';
    if (last != null) {
      final text = chatMessagePreview(context, last);
      preview = last.senderId == currentUserId && !last.isDeleted
          ? '${context.t('chat:you')}: $text'
          : text;
    }
    final muted = theme.colorScheme.onSurfaceVariant;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: ChatAvatar(user: user, presence: presence, size: 48),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      subtitle: Text(
        typing ? context.t('chat:typing') : preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: typing
              ? theme.colorScheme.primary
              : unread > 0
              ? theme.colorScheme.onSurface
              : muted,
          fontStyle: last?.isDeleted == true && !typing
              ? FontStyle.italic
              : null,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatRelativeTime(conversation.sortDate, context.t),
            style: theme.textTheme.labelSmall?.copyWith(color: muted),
          ),
          if (unread > 0) ...[
            const SizedBox(height: 4),
            Semantics(
              label: context.t('chat:unreadCount', {
                'count': unread,
                'formattedCount': unread.humanizedCount(),
              }),
              excludeSemantics: true,
              child: Badge(label: Text(unread.humanizedCount())),
            ),
          ],
        ],
      ),
    );
  }
}
