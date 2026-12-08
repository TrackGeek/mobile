import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../models/chat.dart';
import '../models/presence.dart';
import 'api_client.dart';

class ChatTypingEvent {
  const ChatTypingEvent(this.conversationId, this.userId, this.isTyping);

  final String conversationId;
  final String userId;
  final bool isTyping;
}

class ChatReadEvent {
  const ChatReadEvent(this.conversationId, this.userId, this.lastReadAt);

  final String conversationId;
  final String userId;
  final DateTime lastReadAt;
}

class PresenceUpdateEvent {
  const PresenceUpdateEvent(this.userId, this.state);

  final String userId;
  final PresenceState state;
}

class ChatSocket extends ChangeNotifier {
  ChatSocket(this._api);

  static const _chunk = 100;

  final ApiClient _api;
  io.Socket? _socket;
  String? _key;
  bool _active = true;
  bool _connected = false;
  final _watched = <String>{};

  final _messageNew = StreamController<ChatMessage>.broadcast();
  final _messageDeleted = StreamController<ChatMessage>.broadcast();
  final _read = StreamController<ChatReadEvent>.broadcast();
  final _typing = StreamController<ChatTypingEvent>.broadcast();
  final _presence = StreamController<PresenceUpdateEvent>.broadcast();

  Stream<ChatMessage> get messageNew => _messageNew.stream;
  Stream<ChatMessage> get messageDeleted => _messageDeleted.stream;
  Stream<ChatReadEvent> get read => _read.stream;
  Stream<ChatTypingEvent> get typing => _typing.stream;
  Stream<PresenceUpdateEvent> get presence => _presence.stream;

  bool get connected => _connected;
  bool get active => _active;

  void sync({required bool loggedIn}) {
    final token = _api.bearerToken;
    if (!loggedIn || token == null) {
      disconnect();
      return;
    }
    final key = '${_api.baseUrl}|$token';
    if (key == _key && _socket != null) return;
    _open(key, token);
  }

  void _open(String key, String token) {
    _close();
    _key = key;
    final origin = Uri.parse(_api.baseUrl).origin;
    final options =
        io.OptionBuilder()
            .setTransports(['websocket'])
            .setExtraHeaders({'Authorization': 'Bearer $token'})
            .enableReconnection()
            .enableForceNew()
            .disableAutoConnect()
            .build()
          ..['auth'] = (void Function(Object?) callback) =>
              callback({'active': _active});
    final socket = io.io('$origin/chat', options);
    socket
      ..onConnect((_) {
        _setConnected(true);
        _emitWatch('presence:subscribe', _watched);
      })
      ..onDisconnect((_) => _setConnected(false))
      ..on('message:new', (data) => _forwardMessage(_messageNew, data))
      ..on('message:deleted', (data) => _forwardMessage(_messageDeleted, data))
      ..on('conversation:read', _onRead)
      ..on('typing', _onTyping)
      ..on('presence:update', _onPresence)
      ..connect();
    _socket = socket;
  }

  void disconnect() {
    _close();
    _key = null;
    _watched.clear();
  }

  void _close() {
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      socket
        ..clearListeners()
        ..dispose();
    }
    _setConnected(false);
  }

  void _setConnected(bool value) {
    if (_connected == value) return;
    _connected = value;
    notifyListeners();
  }

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    if (_connected) _socket?.emit('presence:activity', {'active': active});
  }

  void emitTyping(String conversationId, {required bool isTyping}) {
    if (!_connected) return;
    _socket?.emit(isTyping ? 'typing:start' : 'typing:stop', {
      'conversationId': conversationId,
    });
  }

  void subscribe(Iterable<String> userIds) {
    final added = userIds.where(_watched.add).toList();
    if (_connected) _emitWatch('presence:subscribe', added);
  }

  void unsubscribe(Iterable<String> userIds) {
    final removed = userIds.where(_watched.remove).toList();
    if (_connected) _emitWatch('presence:unsubscribe', removed);
  }

  void _emitWatch(String event, Iterable<String> ids) {
    final list = ids.toList();
    for (var i = 0; i < list.length; i += _chunk) {
      final end = i + _chunk < list.length ? i + _chunk : list.length;
      _socket?.emit(event, {'userIds': list.sublist(i, end)});
    }
  }

  void _forwardMessage(StreamController<ChatMessage> sink, Object? data) {
    final message = ChatMessage.tryParse(_asMap(data));
    if (message != null) sink.add(message);
  }

  void _onRead(Object? data) {
    final map = _asMap(data);
    final conversationId = map?['conversationId'];
    final userId = map?['userId'];
    final lastReadAt = DateTime.tryParse('${map?['lastReadAt']}');
    if (conversationId is String && userId is String && lastReadAt != null) {
      _read.add(ChatReadEvent(conversationId, userId, lastReadAt.toLocal()));
    }
  }

  void _onTyping(Object? data) {
    final map = _asMap(data);
    final conversationId = map?['conversationId'];
    final userId = map?['userId'];
    if (conversationId is String && userId is String) {
      _typing.add(
        ChatTypingEvent(conversationId, userId, map?['isTyping'] == true),
      );
    }
  }

  void _onPresence(Object? data) {
    final map = _asMap(data);
    final userId = map?['userId'];
    final state = PresenceState.tryParse(map);
    if (userId is String && state != null) {
      _presence.add(PresenceUpdateEvent(userId, state));
    }
  }

  static Map<String, dynamic>? _asMap(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.map((key, value) => MapEntry('$key', value));
    if (data is List && data.isNotEmpty) return _asMap(data.first);
    return null;
  }

  @override
  void dispose() {
    disconnect();
    _messageNew.close();
    _messageDeleted.close();
    _read.close();
    _typing.close();
    _presence.close();
    super.dispose();
  }
}
