import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../models/presence.dart';
import '../services/chat_socket.dart';
import 'chat_controller.dart';

class ChatThreadController extends ChangeNotifier {
  ChatThreadController({required this.chat, required this.conversationId}) {
    final conversation = chat.find(conversationId);
    _otherUser = conversation?.otherUser;
    _otherUserKnown = conversation != null;
    _otherUserLastReadAt = conversation?.otherUserLastReadAt;
    _fallbackPresence =
        conversation?.otherUserPresence ?? const HiddenPresence();
    _subscriptions = [
      chat.socket.messageNew.listen(_onMessage),
      chat.socket.messageDeleted.listen(_replace),
      chat.socket.read.listen(_onRead),
    ];
  }

  static const typingThrottle = Duration(seconds: 3);
  static const _pageSize = 30;

  final ChatController chat;
  final String conversationId;
  late final List<StreamSubscription<Object>> _subscriptions;

  final _messages = <ChatMessage>[];
  ChatUser? _otherUser;
  bool _otherUserKnown = false;
  DateTime? _otherUserLastReadAt;
  PresenceState _fallbackPresence = const HiddenPresence();
  String? _cursor;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  bool _error = false;
  DateTime? _lastTypingEmit;
  int _localSeq = 0;
  bool _disposed = false;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  ChatUser? get otherUser => _otherUser;
  bool get otherUserKnown => _otherUserKnown;
  bool get otherUserDeleted => _otherUserKnown && _otherUser == null;
  DateTime? get otherUserLastReadAt => _otherUserLastReadAt;
  PresenceState get fallbackPresence => _fallbackPresence;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get loaded => _loaded;
  bool get error => _error;
  String? get currentUserId => chat.currentUserId;

  bool isRead(ChatMessage message) {
    final lastRead = _otherUserLastReadAt;
    return lastRead != null && !message.createdAt.isAfter(lastRead);
  }

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _error = false;
    _notify();
    try {
      final page = await chat.service.messages(
        conversationId,
        limit: _pageSize,
      );
      _messages
        ..clear()
        ..addAll(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasNextPage;
      _otherUser = page.otherUser;
      _otherUserKnown = true;
      _otherUserLastReadAt = page.otherUserLastReadAt;
      _fallbackPresence = page.otherUserPresence;
      final user = page.otherUser;
      if (user != null) chat.presence.seed(user.id, page.otherUserPresence);
      _loaded = true;
    } catch (_) {
      _error = true;
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<void> loadMore() async {
    if (_loadingMore || _loading || !_hasMore || _cursor == null) return;
    _loadingMore = true;
    _notify();
    try {
      final page = await chat.service.messages(
        conversationId,
        cursor: _cursor,
        limit: _pageSize,
      );
      final known = {for (final message in _messages) message.id};
      _messages.addAll(page.items.where((item) => !known.contains(item.id)));
      _cursor = page.nextCursor;
      _hasMore = page.hasNextPage;
    } catch (_) {
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  Future<void> send(ChatMessageType type, String content) async {
    stopTyping();
    final local = ChatMessage(
      id: 'local-${_localSeq++}',
      conversationId: conversationId,
      senderId: currentUserId,
      type: type,
      content: content,
      createdAt: DateTime.now(),
      pending: true,
    );
    _messages.insert(0, local);
    _notify();
    try {
      final sent = await chat.service.send(
        conversationId,
        type: type,
        content: content,
      );
      _reconcile(local.id, sent);
    } catch (_) {
      _messages.removeWhere((m) => m.id == local.id);
      _notify();
      rethrow;
    }
  }

  Future<int> sendImages(List<ChatImageUpload> images) async {
    if (images.isEmpty) return 0;
    stopTyping();
    final locals = [
      for (final image in images)
        ChatMessage(
          id: 'local-${_localSeq++}',
          conversationId: conversationId,
          senderId: currentUserId,
          type: ChatMessageType.image,
          content: null,
          createdAt: DateTime.now(),
          imageWidth: image.width,
          imageHeight: image.height,
          localBytes: image.bytes,
          pending: true,
        ),
    ];
    for (final local in locals) {
      _messages.insert(0, local);
    }
    _notify();
    var failures = 0;
    for (var i = 0; i < images.length && !_disposed; i++) {
      final image = images[i];
      try {
        final sent = await chat.service.sendImage(
          conversationId,
          image.bytes,
          filename: image.filename,
          mimeType: image.mimeType,
        );
        _reconcile(locals[i].id, sent);
      } catch (_) {
        failures++;
        _messages.removeWhere((m) => m.id == locals[i].id);
        _notify();
      }
    }
    return failures;
  }

  void _reconcile(String localId, ChatMessage sent) {
    final index = _messages.indexWhere((m) => m.id == localId);
    if (index < 0) return;
    if (_messages.any((m) => m.id == sent.id)) {
      _messages.removeAt(index);
    } else {
      _messages[index] = sent;
    }
    _notify();
  }

  Future<void> delete(String messageId) async {
    final deleted = await chat.service.delete(messageId);
    _replace(deleted);
  }

  void onComposerChanged(String text) {
    if (text.trim().isEmpty) {
      stopTyping();
      return;
    }
    final now = DateTime.now();
    final last = _lastTypingEmit;
    if (last != null && now.difference(last) < typingThrottle) return;
    _lastTypingEmit = now;
    chat.socket.emitTyping(conversationId, isTyping: true);
  }

  void stopTyping() {
    if (_lastTypingEmit == null) return;
    _lastTypingEmit = null;
    chat.socket.emitTyping(conversationId, isTyping: false);
  }

  void _onMessage(ChatMessage message) {
    if (message.conversationId != conversationId) return;
    if (_messages.any((m) => m.id == message.id)) return;
    if (message.senderId == currentUserId) {
      final pending = message.type == ChatMessageType.image
          ? _messages.lastIndexWhere(
              (m) => m.pending && m.type == ChatMessageType.image,
            )
          : _messages.indexWhere(
              (m) =>
                  m.pending &&
                  m.type == message.type &&
                  m.content == message.content,
            );
      if (pending >= 0) {
        _messages[pending] = message;
        _notify();
        return;
      }
    }
    _messages.insert(0, message);
    _notify();
  }

  void _replace(ChatMessage message) {
    if (message.conversationId != conversationId) return;
    final index = _messages.indexWhere((m) => m.id == message.id);
    if (index < 0) return;
    _messages[index] = message;
    _notify();
  }

  void _onRead(ChatReadEvent event) {
    if (event.conversationId != conversationId) return;
    if (event.userId == currentUserId) return;
    final current = _otherUserLastReadAt;
    if (current != null && !event.lastReadAt.isAfter(current)) return;
    _otherUserLastReadAt = event.lastReadAt;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopTyping();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
