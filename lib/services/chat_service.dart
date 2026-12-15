import '../app/dataxamas.dart';
import '../models/api_exception.dart';
import '../models/chat.dart';
import '../models/paginated_page.dart';
import '../models/presence.dart';
import 'api_client.dart';

class ChatService {
  const ChatService(this._api);

  final ApiClient _api;

  Future<List<ChatFriend>> friends({Future<void>? cancelWhen}) async {
    final res = await _api.requestJson(
      'GET',
      'chat/friends',
      cancelWhen: cancelWhen,
    );
    final raw = res.json?['friends'];
    if (raw is! List) throw const ApiException(ApiFailure.invalidResponse);
    try {
      return [
        for (final item in raw)
          if (item is Map<String, dynamic>) ChatFriend.fromJson(item),
      ];
    } on TypeError {
      throw const ApiException(ApiFailure.invalidResponse);
    } on FormatException {
      throw const ApiException(ApiFailure.invalidResponse);
    }
  }

  Future<PaginatedPage<ChatConversation>> conversations({
    int page = 1,
    int itemsPerPage = 20,
    Future<void>? cancelWhen,
  }) async {
    final res = await _api.requestJson(
      'GET',
      'chat/conversations',
      query: {'page': '$page', 'itemsPerPage': '$itemsPerPage'},
      cancelWhen: cancelWhen,
    );
    final raw = res.json?['conversations'];
    if (raw is! Map<String, dynamic>) {
      throw const ApiException(ApiFailure.invalidResponse);
    }
    try {
      return PaginatedPage.fromJson(raw, ChatConversation.fromJson);
    } on TypeError {
      throw const ApiException(ApiFailure.invalidResponse);
    } on FormatException {
      throw const ApiException(ApiFailure.invalidResponse);
    }
  }

  Future<ChatConversation> start(String userId) async {
    final res = await _api.requestJson(
      'POST',
      'chat/conversations',
      body: {'userId': userId},
    );
    final raw = res.json?['conversation'];
    if (raw is! Map<String, dynamic>) {
      throw const ApiException(ApiFailure.invalidResponse);
    }
    try {
      return ChatConversation.fromJson(raw);
    } on TypeError {
      throw const ApiException(ApiFailure.invalidResponse);
    } on FormatException {
      throw const ApiException(ApiFailure.invalidResponse);
    }
  }

  Future<ChatMessagesPage> messages(
    String conversationId, {
    String? cursor,
    int limit = 30,
    Future<void>? cancelWhen,
  }) async {
    final res = await _api.requestJson(
      'GET',
      'chat/conversations/$conversationId/messages',
      query: {'limit': '$limit', 'cursor': ?cursor},
      cancelWhen: cancelWhen,
    );
    final json = res.json;
    final raw = json?['messages'];
    if (json == null || raw is! Map<String, dynamic>) {
      throw const ApiException(ApiFailure.invalidResponse);
    }
    final items = raw['items'];
    if (items is! List) throw const ApiException(ApiFailure.invalidResponse);
    try {
      final lastRead = json['otherUserLastReadAt'];
      return ChatMessagesPage(
        items: [
          for (final item in items)
            if (item is Map<String, dynamic>) ChatMessage.fromJson(item),
        ],
        nextCursor: raw['nextCursor'] as String?,
        hasNextPage: raw['hasNextPage'] == true,
        otherUser: ChatUser.tryParse(json['otherUser']),
        otherUserPresence:
            PresenceState.tryParse(json['otherUserPresence']) ??
            const HiddenPresence(),
        otherUserLastReadAt: lastRead is String
            ? DateTime.tryParse(lastRead)?.toLocal()
            : null,
      );
    } on TypeError {
      throw const ApiException(ApiFailure.invalidResponse);
    } on FormatException {
      throw const ApiException(ApiFailure.invalidResponse);
    }
  }

  Future<ChatMessage> send(
    String conversationId, {
    required ChatMessageType type,
    required String content,
  }) async {
    final res = await _api.requestJson(
      'POST',
      'chat/conversations/$conversationId/messages',
      body: {
        'type': switch (type) {
          ChatMessageType.sticker => 'Sticker',
          ChatMessageType.text => 'Text',
          ChatMessageType.image => throw ArgumentError.value(
            type,
            'type',
            'use sendImage',
          ),
        },
        'content': content,
      },
    );
    dataxamas.track('chat_message_send', {'type': type.name});
    return _message(res.json?['message']);
  }

  Future<ChatMessage> sendImage(
    String conversationId,
    List<int> bytes, {
    required String filename,
    String? mimeType,
  }) async {
    final res = await _api.sendMultipart(
      'POST',
      'chat/conversations/$conversationId/images',
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
    );
    dataxamas.track('chat_message_send', {'type': ChatMessageType.image.name});
    return _message(res.json?['message']);
  }

  Future<ChatMessage> delete(String messageId) async {
    final res = await _api.requestJson('DELETE', 'chat/messages/$messageId');
    return _message(res.json?['message']);
  }

  Future<void> markRead(String conversationId) =>
      _api.requestJson('POST', 'chat/conversations/$conversationId/read');

  ChatMessage _message(Object? raw) {
    final message = ChatMessage.tryParse(raw);
    if (message == null) throw const ApiException(ApiFailure.invalidResponse);
    return message;
  }
}
