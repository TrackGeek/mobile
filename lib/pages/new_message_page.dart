import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../components/chat/chat_avatar.dart';
import '../components/chat/presence_widgets.dart';
import '../components/layout/bottom_padding.dart';
import '../components/layout/content_frame.dart';
import '../controllers/chat_controller.dart';
import '../l10n/l10n_context.dart';
import '../models/chat.dart';
import '../models/presence.dart';
import '../services/report_service.dart';
import '../styles/tg_layout.dart';
import 'chat_thread_page.dart';

class NewMessagePage extends StatefulWidget {
  const NewMessagePage({
    super.key,
    required this.chat,
    required this.reports,
    this.onOpenUser,
  });

  final ChatController chat;
  final ReportService reports;
  final ValueChanged<String>? onOpenUser;

  @override
  State<NewMessagePage> createState() => _NewMessagePageState();
}

class _NewMessagePageState extends State<NewMessagePage> {
  final _search = TextEditingController();
  List<ChatFriend> _friends = const [];
  Set<String> _watched = const {};
  bool _loading = true;
  bool _error = false;
  String? _starting;

  ChatController get _chat => widget.chat;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    _chat.presence.unwatch(_watched);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final friends = await _chat.service.friends();
      if (!mounted) return;
      for (final friend in friends) {
        _chat.presence.seed(friend.user.id, friend.presence);
      }
      final ids = {for (final friend in friends) friend.user.id};
      _chat.presence
        ..watch(ids.difference(_watched))
        ..unwatch(_watched.difference(ids));
      _watched = ids;
      setState(() {
        _friends = friends;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  Future<void> _start(ChatFriend friend) async {
    if (_starting != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _starting = friend.user.id);
    final navigator = Navigator.of(context);
    try {
      await startChatWith(
        context,
        chat: _chat,
        reports: widget.reports,
        userId: friend.user.id,
        onOpenUser: widget.onOpenUser,
        replace: true,
      );
    } finally {
      if (mounted && navigator.mounted) setState(() => _starting = null);
    }
  }

  PresenceState _presenceOf(ChatFriend friend) =>
      _chat.presence.of(friend.user.id) ?? friend.presence;

  bool _matches(ChatFriend friend, String query) {
    if (query.isEmpty) return true;
    final user = friend.user;
    return user.name.toLowerCase().contains(query) ||
        user.username.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('chat:newMessage'))),
      body: ContentFrame(
        maxWidth: TgLayout.readingWidth,
        child: ListenableBuilder(
          listenable: _chat.presence,
          builder: (context, _) => _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.t('common:somethingWentWrong'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: _load,
              child: Text(context.t('common:tryAgain')),
            ),
          ],
        ),
      );
    }
    if (_friends.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const HugeIcon(icon: HugeIcons.strokeRoundedUserGroup, size: 40),
              const SizedBox(height: 12),
              Text(
                context.t('chat:emptyFriends.title'),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                context.t('chat:emptyFriends.description'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    final query = _search.text.trim().toLowerCase();
    final online = <ChatFriend>[];
    final offline = <ChatFriend>[];
    for (final friend in _friends) {
      if (!_matches(friend, query)) continue;
      (_presenceOf(friend).isAvailable ? online : offline).add(friend);
    }

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(title, style: theme.textTheme.titleSmall),
    );

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: BottomPadding.of(context, minimum: 24)),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.t('chat:searchFriends'),
              prefixIcon: const Padding(
                padding: EdgeInsets.all(12),
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedSearch01,
                  size: 20,
                ),
              ),
              isDense: true,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (online.isNotEmpty) ...[
          section(context.t('chat:statusOnline')),
          for (final friend in online) _tile(friend),
        ],
        if (offline.isNotEmpty) ...[
          section(context.t('chat:statusOffline')),
          for (final friend in offline) _tile(friend),
        ],
      ],
    );
  }

  Widget _tile(ChatFriend friend) {
    final user = friend.user;
    final presence = _presenceOf(friend);
    final name = user.name.trim().isEmpty ? user.username : user.name.trim();
    final status = presenceText(context, presence);
    return ListTile(
      onTap: _starting == null ? () => _start(friend) : null,
      leading: ChatAvatar(user: user, presence: presence),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        status == null ? '@${user.username}' : '@${user.username} · $status',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: _starting == user.id
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
    );
  }
}
