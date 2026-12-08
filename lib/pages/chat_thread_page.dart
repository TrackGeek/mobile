import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../components/chat/chat_avatar.dart';
import '../components/chat/chat_composer.dart';
import '../components/chat/message_bubble.dart';
import '../components/chat/presence_widgets.dart';
import '../components/layout/bottom_padding.dart';
import '../components/layout/content_frame.dart';
import '../components/layout/spring_sheet.dart';
import '../components/report/report_sheet.dart';
import '../components/settings/settings_card.dart';
import '../controllers/chat_controller.dart';
import '../controllers/chat_thread_controller.dart';
import '../l10n/l10n_context.dart';
import '../models/chat.dart';
import '../models/presence.dart';
import '../services/notification_alerts.dart';
import '../services/report_service.dart';
import '../styles/tg_layout.dart';
import '../utils/haptics.dart';

Future<void> openChatThread(
  BuildContext context, {
  required ChatController chat,
  required ReportService reports,
  required String conversationId,
  ValueChanged<String>? onOpenUser,
  bool replace = false,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  final route = MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/messages/thread'),
    builder: (_) => ChatThreadPage(
      chat: chat,
      reports: reports,
      conversationId: conversationId,
      onOpenUser: onOpenUser,
    ),
  );
  final navigator = Navigator.of(context);
  return replace ? navigator.pushReplacement(route) : navigator.push(route);
}

Future<void> startChatWith(
  BuildContext context, {
  required ChatController chat,
  required ReportService reports,
  required String userId,
  ValueChanged<String>? onOpenUser,
  bool replace = false,
}) async {
  final ChatConversation conversation;
  try {
    conversation = await chat.start(userId);
  } catch (_) {
    if (context.mounted) {
      HapticsHelper.error();
      showSettingsToast(context, context.t('chat:startError'), error: true);
    }
    return;
  }
  if (!context.mounted) return;
  await openChatThread(
    context,
    chat: chat,
    reports: reports,
    conversationId: conversation.id,
    onOpenUser: onOpenUser,
    replace: replace,
  );
}

class ChatThreadPage extends StatefulWidget {
  const ChatThreadPage({
    super.key,
    required this.chat,
    required this.reports,
    required this.conversationId,
    this.onOpenUser,
  });

  final ChatController chat;
  final ReportService reports;
  final String conversationId;
  final ValueChanged<String>? onOpenUser;

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage>
    with WidgetsBindingObserver {
  late final ChatThreadController _thread = ChatThreadController(
    chat: widget.chat,
    conversationId: widget.conversationId,
  );
  final _scroll = ScrollController();
  late final StreamSubscription<ChatMessage> _incoming;
  String? _watchedUserId;
  bool _resumed = true;

  ChatController get _chat => widget.chat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chat.activeConversationId = widget.conversationId;
    _scroll.addListener(_maybeLoadMore);
    _thread.addListener(_syncWatch);
    _incoming = _chat.socket.messageNew.listen(_onIncoming);
    unawaited(NotificationAlerts.cancelChat(widget.conversationId));
    _syncWatch();
    unawaited(_thread.load().then((_) => _markRead()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_chat.activeConversationId == widget.conversationId) {
      _chat.activeConversationId = null;
    }
    _incoming.cancel();
    final watched = _watchedUserId;
    if (watched != null) _chat.presence.unwatch([watched]);
    _thread
      ..removeListener(_syncWatch)
      ..dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed) _markRead();
  }

  void _syncWatch() {
    final id = _thread.otherUser?.id;
    if (id == _watchedUserId) return;
    final previous = _watchedUserId;
    if (previous != null) _chat.presence.unwatch([previous]);
    if (id != null) _chat.presence.watch([id]);
    _watchedUserId = id;
  }

  void _onIncoming(ChatMessage message) {
    if (message.conversationId != widget.conversationId) return;
    if (message.senderId == _chat.currentUserId) return;
    if (_resumed) _markRead();
  }

  void _markRead() {
    if (!mounted || !_resumed) return;
    unawaited(_chat.markRead(widget.conversationId));
    unawaited(NotificationAlerts.cancelChat(widget.conversationId));
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      unawaited(_thread.loadMore());
    }
  }

  void _scrollToLatest() {
    if (_scroll.hasClients && _scroll.offset > 0) {
      unawaited(
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Future<void> _send(ChatMessageType type, String content) async {
    HapticsHelper.light();
    _scrollToLatest();
    try {
      await _thread.send(type, content);
    } catch (_) {
      if (mounted) {
        showSettingsToast(context, context.t('chat:sendError'), error: true);
      }
    }
  }

  Future<void> _sendImages(List<ChatImageUpload> images) async {
    HapticsHelper.light();
    _scrollToLatest();
    final failures = await _thread.sendImages(images);
    if (failures > 0 && mounted) {
      HapticsHelper.error();
      showSettingsToast(
        context,
        context.t('chat:imageUploadError'),
        error: true,
      );
    }
  }

  void _openUser() {
    final username = _thread.otherUser?.username;
    if (username == null || username.isEmpty) return;
    widget.onOpenUser?.call(username);
  }

  void _showMessageActions(ChatMessage message) {
    final isOwn = message.senderId == _chat.currentUserId;
    if (message.isDeleted || message.pending) return;
    HapticsHelper.selection();
    FocusManager.instance.primaryFocus?.unfocus();
    showSpringBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.only(bottom: BottomPadding.of(context)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isOwn)
                  ListTile(
                    leading: HugeIcon(
                      icon: HugeIcons.strokeRoundedDelete02,
                      color: scheme.error,
                    ),
                    title: Text(
                      context.t('chat:deleteMessage'),
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _confirmDelete(message);
                    },
                  )
                else
                  ListTile(
                    leading: const HugeIcon(
                      icon: HugeIcons.strokeRoundedFlag02,
                    ),
                    title: Text(
                      reportTargetLabel(context, ReportTargetType.message),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      showReportSheet(
                        context,
                        service: widget.reports,
                        targetType: ReportTargetType.message,
                        targetId: message.id,
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(ChatMessage message) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(dialogContext.t('chat:deleteConfirmTitle')),
            content: Text(dialogContext.t('chat:deleteConfirmDescription')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(dialogContext.t('common:cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                ),
                child: Text(dialogContext.t('common:delete')),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    try {
      await _thread.delete(message.id);
    } catch (_) {
      if (mounted) {
        showSettingsToast(context, context.t('chat:deleteError'), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_thread, _chat, _chat.presence]),
      builder: (context, _) {
        final user = _thread.otherUser;
        final presence =
            _chat.presence.of(user?.id) ?? _thread.fallbackPresence;
        final typing = _chat.isTyping(widget.conversationId);
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: _Header(
              user: user,
              deleted: _thread.otherUserDeleted,
              subtitle: typing
                  ? Text(
                      context.t('chat:typing'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    )
                  : PresenceLabel(state: presence),
              presence: presence,
              onTap: user == null ? null : _openUser,
            ),
          ),
          body: ContentFrame(
            maxWidth: TgLayout.readingWidth,
            child: Column(
              children: [
                Expanded(child: _buildMessages(context, typing)),
                ChatComposer(
                  enabled: !_thread.otherUserDeleted,
                  onChanged: _thread.onComposerChanged,
                  onSend: _send,
                  onSendImages: _sendImages,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessages(BuildContext context, bool typing) {
    final theme = Theme.of(context);
    final messages = _thread.messages;
    if (_thread.loading && !_thread.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_thread.error && messages.isEmpty) {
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
              onPressed: _thread.load,
              child: Text(context.t('common:tryAgain')),
            ),
          ],
        ),
      );
    }
    if (messages.isEmpty && !typing) {
      return Center(
        child: Text(
          context.t('chat:emptyMessages'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final offset = typing ? 1 : 0;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: messages.length + offset + (_thread.loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (typing && index == 0) return const TypingBubble();
        final position = index - offset;
        if (position >= messages.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final message = messages[position];
        final isOwn = message.senderId == _chat.currentUserId;
        return MessageBubble(
          key: ValueKey(message.id),
          message: message,
          isOwn: isOwn,
          isRead: isOwn && _thread.isRead(message),
          onLongPress: () => _showMessageActions(message),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.user,
    required this.deleted,
    required this.subtitle,
    required this.presence,
    this.onTap,
  });

  final ChatUser? user;
  final bool deleted;
  final Widget subtitle;
  final PresenceState presence;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final current = user;
    final theme = Theme.of(context);
    final name = current?.name.trim();
    final title = current != null
        ? (name == null || name.isEmpty ? current.username : name)
        : context.t(deleted ? 'chat:deletedUser' : 'chat:unknownUser');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          children: [
            ChatAvatar(user: current, presence: presence, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  subtitle,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
