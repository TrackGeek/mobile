import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../services/chat_service.dart';
import '../services/chat_socket.dart';
import 'presence_controller.dart';

class ChatController extends ChangeNotifier {
  ChatController({
    required this.service,
    required this.socket,
    required this.presence,
    required String? Function() currentUserId,
  }) : _currentUserIdOf = currentUserId {
    _subscriptions = [
      socket.messageNew.listen(_onMessage),
      socket.messageDeleted.listen(_onDeleted),
      socket.read.listen(_onRead),
      socket.typing.listen(_onTyping),
    ];
    socket.addListener(_onSocketChanged);
  }

  static const typingTimeout = Duration(seconds: 5);
  static const _pageSize = 20;

  final ChatService service;
  final ChatSocket socket;
  final PresenceController presence;
  final String? Function() _currentUserIdOf;
  late final List<StreamSubscription<Object>> _subscriptions;

  final _items = <ChatConversation>[];
  final _typing = <String, Timer>{};
  int _page = 1;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  bool _error = false;
  bool _wasConnected = false;
  String? activeConversationId;

  List<ChatConversation> get conversations => List.unmodifiable(_items);
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get loaded => _loaded;
  bool get error => _error;
  String? get currentUserId => _currentUserIdOf();

  int get unreadTotal =>
      _items.fold(0, (sum, conversation) => sum + conversation.unreadCount);

  bool isTyping(String conversationId) => _typing.containsKey(conversationId);

  ChatConversation? find(String conversationId) {
    for (final conversation in _items) {
      if (conversation.id == conversationId) return conversation;
    }
    return null;
  }

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _error = false;
    notifyListeners();
    try {
      final page = await service.conversations(itemsPerPage: _pageSize);
      _items
        ..clear()
        ..addAll(page.items);
      _page = page.inPage;
      _hasMore = page.hasNextPage;
      _loaded = true;
      _seedPresence(page.items);
    } catch (_) {
      _error = true;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> loadMore() async {
    if (_loadingMore || _loading || !_hasMore) return;
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await service.conversations(
        page: _page + 1,
        itemsPerPage: _pageSize,
      );
      final known = {for (final item in _items) item.id};
      _items.addAll(page.items.where((item) => !known.contains(item.id)));
      _page = page.inPage;
      _hasMore = page.hasNextPage;
      _seedPresence(page.items);
    } catch (_) {
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<ChatConversation> start(String userId) async {
    final conversation = await service.start(userId);
    if (find(conversation.id) == null) {
      _items.add(conversation);
      _sort();
      notifyListeners();
    }
    return conversation;
  }

  Future<void> markRead(String conversationId) async {
    final index = _indexOf(conversationId);
    if (index >= 0 && _items[index].unreadCount > 0) {
      _items[index] = _items[index].copyWith(unreadCount: 0);
      notifyListeners();
    }
    try {
      await service.markRead(conversationId);
    } catch (_) {}
  }

  void reset() {
    _items.clear();
    for (final timer in _typing.values) {
      timer.cancel();
    }
    _typing.clear();
    _page = 1;
    _hasMore = false;
    _loaded = false;
    _error = false;
    activeConversationId = null;
    notifyListeners();
  }

  void _seedPresence(Iterable<ChatConversation> items) {
    for (final item in items) {
      final user = item.otherUser;
      if (user != null) presence.seed(user.id, item.otherUserPresence);
    }
  }

  int _indexOf(String conversationId) =>
      _items.indexWhere((item) => item.id == conversationId);

  void _sort() => _items.sort((a, b) => b.sortDate.compareTo(a.sortDate));

  void _onMessage(ChatMessage message) {
    final index = _indexOf(message.conversationId);
    if (index < 0) {
      if (_loaded) unawaited(load());
      return;
    }
    final mine = message.senderId == _currentUserIdOf();
    final current = _items[index];
    final countsAsUnread =
        !mine && activeConversationId != message.conversationId;
    _items[index] = current.copyWith(
      lastMessage: message,
      lastMessageAt: message.createdAt,
      unreadCount: countsAsUnread ? current.unreadCount + 1 : null,
    );
    if (!mine) _clearTyping(message.conversationId, notify: false);
    _sort();
    notifyListeners();
  }

  void _onDeleted(ChatMessage message) {
    final index = _indexOf(message.conversationId);
    if (index < 0 || _items[index].lastMessage?.id != message.id) return;
    _items[index] = _items[index].copyWith(lastMessage: message);
    notifyListeners();
  }

  void _onRead(ChatReadEvent event) {
    final index = _indexOf(event.conversationId);
    if (index < 0) return;
    _items[index] = event.userId == _currentUserIdOf()
        ? _items[index].copyWith(unreadCount: 0)
        : _items[index].copyWith(otherUserLastReadAt: event.lastReadAt);
    notifyListeners();
  }

  void _onTyping(ChatTypingEvent event) {
    if (event.userId == _currentUserIdOf()) return;
    if (!event.isTyping) {
      _clearTyping(event.conversationId);
      return;
    }
    final existed = _typing.remove(event.conversationId)?..cancel();
    _typing[event.conversationId] = Timer(
      typingTimeout,
      () => _clearTyping(event.conversationId),
    );
    if (existed == null) notifyListeners();
  }

  void _clearTyping(String conversationId, {bool notify = true}) {
    final timer = _typing.remove(conversationId);
    if (timer == null) return;
    timer.cancel();
    if (notify) notifyListeners();
  }

  void _onSocketChanged() {
    final connected = socket.connected;
    if (connected && !_wasConnected && _loaded) unawaited(load());
    _wasConnected = connected;
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    socket.removeListener(_onSocketChanged);
    for (final timer in _typing.values) {
      timer.cancel();
    }
    super.dispose();
  }
}
