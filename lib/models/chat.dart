import 'dart:typed_data';

import 'presence.dart';

const chatStickerId = 'trackgeek-logo';
const chatMessageMaxLength = 2000;

enum ChatMessageType { text, sticker, image }

enum ChatDeletedBy { author, admin }

Map<String, dynamic>? _map(Object? value) =>
    value is Map<String, dynamic> ? value : null;

int? _int(Object? value) => value is num ? value.toInt() : null;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

class ChatUser {
  const ChatUser({
    required this.id,
    required this.name,
    required this.username,
    this.avatarUrl,
    this.avatarFrame,
  });

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    final profile = _map(json['profile']);
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('ChatUser.id');
    }
    return ChatUser(
      id: id,
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      avatarUrl: profile?['avatarUrl'] as String?,
      avatarFrame: profile?['avatarFrame'] as String?,
    );
  }

  static ChatUser? tryParse(Object? json) {
    final map = _map(json);
    return map == null ? null : ChatUser.fromJson(map);
  }

  final String id;
  final String name;
  final String username;
  final String? avatarUrl;
  final String? avatarFrame;
}

class ChatFriend {
  const ChatFriend({required this.user, required this.presence});

  factory ChatFriend.fromJson(Map<String, dynamic> json) => ChatFriend(
    user: ChatUser.fromJson(json),
    presence:
        PresenceState.tryParse(json['presence']) ?? const HiddenPresence(),
  );

  final ChatUser user;
  final PresenceState presence;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    required this.content,
    required this.createdAt,
    this.deletedAt,
    this.deletedBy,
    this.imageWidth,
    this.imageHeight,
    this.localBytes,
    this.pending = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final conversationId = json['conversationId'];
    final createdAt = _date(json['createdAt']);
    if (id is! String || conversationId is! String || createdAt == null) {
      throw const FormatException('ChatMessage');
    }
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: json['senderId'] as String?,
      type: switch (json['type']) {
        'Sticker' => ChatMessageType.sticker,
        'Image' => ChatMessageType.image,
        _ => ChatMessageType.text,
      },
      content: json['content'] as String?,
      createdAt: createdAt,
      deletedAt: _date(json['deletedAt']),
      deletedBy: switch (json['deletedBy']) {
        'Admin' => ChatDeletedBy.admin,
        'Author' => ChatDeletedBy.author,
        _ => null,
      },
      imageWidth: _int(json['imageWidth']),
      imageHeight: _int(json['imageHeight']),
    );
  }

  static ChatMessage? tryParse(Object? json) {
    final map = _map(json);
    if (map == null) return null;
    try {
      return ChatMessage.fromJson(map);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  final String id;
  final String conversationId;
  final String? senderId;
  final ChatMessageType type;
  final String? content;
  final DateTime createdAt;
  final DateTime? deletedAt;
  final ChatDeletedBy? deletedBy;
  final int? imageWidth;
  final int? imageHeight;
  final Uint8List? localBytes;
  final bool pending;

  bool get isDeleted => deletedAt != null;
}

class ChatImageUpload {
  const ChatImageUpload({
    required this.bytes,
    required this.filename,
    this.mimeType,
    this.width,
    this.height,
  });

  final Uint8List bytes;
  final String filename;
  final String? mimeType;
  final int? width;
  final int? height;
}

String chatMessagePreviewText(
  ChatMessage message,
  String Function(String key) translate,
) {
  if (message.isDeleted) {
    return translate(
      message.deletedBy == ChatDeletedBy.admin
          ? 'chat:removedByAdmin'
          : 'chat:deleted',
    );
  }
  return switch (message.type) {
    ChatMessageType.sticker => translate('chat:stickerPreview'),
    ChatMessageType.image => translate('chat:imagePreview'),
    ChatMessageType.text => message.content ?? '',
  };
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.createdAt,
    this.lastMessageAt,
    this.otherUser,
    this.lastMessage,
    this.unreadCount = 0,
    this.otherUserLastReadAt,
    this.otherUserPresence = const HiddenPresence(),
  });

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String) throw const FormatException('ChatConversation.id');
    final unread = json['unreadCount'];
    return ChatConversation(
      id: id,
      createdAt: _date(json['createdAt']) ?? DateTime.now(),
      lastMessageAt: _date(json['lastMessageAt']),
      otherUser: ChatUser.tryParse(json['otherUser']),
      lastMessage: ChatMessage.tryParse(json['lastMessage']),
      unreadCount: unread is num ? unread.toInt() : 0,
      otherUserLastReadAt: _date(json['otherUserLastReadAt']),
      otherUserPresence:
          PresenceState.tryParse(json['otherUserPresence']) ??
          const HiddenPresence(),
    );
  }

  final String id;
  final DateTime createdAt;
  final DateTime? lastMessageAt;
  final ChatUser? otherUser;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final DateTime? otherUserLastReadAt;
  final PresenceState otherUserPresence;

  DateTime get sortDate => lastMessageAt ?? createdAt;

  ChatConversation copyWith({
    ChatMessage? lastMessage,
    DateTime? lastMessageAt,
    int? unreadCount,
    DateTime? otherUserLastReadAt,
  }) => ChatConversation(
    id: id,
    createdAt: createdAt,
    lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    otherUser: otherUser,
    lastMessage: lastMessage ?? this.lastMessage,
    unreadCount: unreadCount ?? this.unreadCount,
    otherUserLastReadAt: otherUserLastReadAt ?? this.otherUserLastReadAt,
    otherUserPresence: otherUserPresence,
  );
}

class ChatMessagesPage {
  const ChatMessagesPage({
    required this.items,
    required this.nextCursor,
    required this.hasNextPage,
    required this.otherUser,
    required this.otherUserPresence,
    required this.otherUserLastReadAt,
  });

  final List<ChatMessage> items;
  final String? nextCursor;
  final bool hasNextPage;
  final ChatUser? otherUser;
  final PresenceState otherUserPresence;
  final DateTime? otherUserLastReadAt;
}
