import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackgeek/app/api_config.dart';
import 'package:trackgeek/models/api_exception.dart';
import 'package:trackgeek/models/chat.dart';
import 'package:trackgeek/models/presence.dart';
import 'package:trackgeek/services/api_client.dart';
import 'package:trackgeek/services/chat_service.dart';

void main() {
  final requests = <http.Request>[];

  ChatService service(Object? response, {int status = 200}) {
    final api = ApiClient(
      config: ApiConfig(baseUrl: 'https://api.example.test'),
      client: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(utf8.encode(jsonEncode(response)), status);
      }),
    );
    addTearDown(api.close);
    return ChatService(api);
  }

  setUp(requests.clear);

  final invalidResponse = throwsA(
    isA<ApiException>().having(
      (e) => e.failure,
      'failure',
      ApiFailure.invalidResponse,
    ),
  );

  Map<String, dynamic> user(String id) => {
    'id': id,
    'name': 'Name $id',
    'username': 'user_$id',
    'profile': {'avatarUrl': 'https://cdn.example.test/$id.png'},
  };

  Map<String, dynamic> message({
    String id = 'm1',
    Object? content = 'hello',
    String? deletedBy,
    String type = 'Text',
  }) => {
    'id': id,
    'conversationId': 'c1',
    'senderId': 'u2',
    'type': type,
    'content': content,
    'deletedAt': deletedBy == null ? null : '2026-11-18T10:00:00.000Z',
    'deletedBy': deletedBy,
    'createdAt': '2026-11-18T09:00:00.000Z',
  };

  test('friends parses users with presence', () async {
    final friends = await service({
      'friends': [
        {
          ...user('u2'),
          'presence': {'status': 'online', 'lastSeenAt': null},
        },
        {
          ...user('u3'),
          'presence': {'hidden': true},
        },
        {
          ...user('u4'),
          'presence': {
            'status': 'offline',
            'lastSeenAt': '2026-11-18T08:00:00.000Z',
          },
        },
      ],
    }).friends();

    expect(requests.single.method, 'GET');
    expect(requests.single.url.path, '/chat/friends');
    expect(friends.map((f) => f.user.id), ['u2', 'u3', 'u4']);
    expect(friends[0].user.avatarUrl, 'https://cdn.example.test/u2.png');
    expect(friends[0].presence, const VisiblePresence(PresenceStatus.online));
    expect(friends[0].presence.isAvailable, isTrue);
    expect(friends[1].presence, isA<HiddenPresence>());
    final offline = friends[2].presence as VisiblePresence;
    expect(offline.status, PresenceStatus.offline);
    expect(offline.lastSeenAt, DateTime.utc(2026, 11, 18, 8).toLocal());
  });

  test('friends rejects malformed payloads', () async {
    for (final response in [
      <String, dynamic>{},
      {'friends': 'nope'},
      {
        'friends': [
          {'name': 'missing id'},
        ],
      },
    ]) {
      await expectLater(service(response).friends(), invalidResponse);
    }
  });

  test('conversations sends pagination and parses envelope', () async {
    final page = await service({
      'conversations': {
        'total': 1,
        'pages': 1,
        'inPage': 1,
        'itemsInPage': 1,
        'itemsPerPage': 20,
        'items': [
          {
            'id': 'c1',
            'createdAt': '2026-11-18T07:00:00.000Z',
            'lastMessageAt': '2026-11-18T09:00:00.000Z',
            'otherUser': user('u2'),
            'lastMessage': message(content: null, deletedBy: 'Admin'),
            'unreadCount': 3,
            'otherUserLastReadAt': '2026-11-18T08:30:00.000Z',
            'otherUserPresence': {'status': 'away', 'lastSeenAt': null},
          },
        ],
      },
    }).conversations(page: 2);

    final request = requests.single;
    expect(request.url.path, '/chat/conversations');
    expect(request.url.queryParameters, {'page': '2', 'itemsPerPage': '20'});
    final conversation = page.items.single;
    expect(conversation.otherUser?.username, 'user_u2');
    expect(conversation.unreadCount, 3);
    expect(conversation.lastMessage?.isDeleted, isTrue);
    expect(conversation.lastMessage?.content, isNull);
    expect(conversation.lastMessage?.deletedBy, ChatDeletedBy.admin);
    expect(
      conversation.otherUserPresence,
      const VisiblePresence(PresenceStatus.away),
    );
  });

  test('conversations rejects malformed envelopes', () async {
    for (final response in [
      <String, dynamic>{},
      {'conversations': []},
      {
        'conversations': {'items': []},
      },
    ]) {
      await expectLater(service(response).conversations(), invalidResponse);
    }
  });

  test('start posts the user id', () async {
    final conversation = await service({
      'conversation': {
        'id': 'c1',
        'createdAt': '2026-11-18T07:00:00.000Z',
        'otherUser': user('u2'),
      },
    }).start('u2');

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/chat/conversations');
    expect(jsonDecode(request.body), {'userId': 'u2'});
    expect(conversation.id, 'c1');
    expect(conversation.otherUserPresence, isA<HiddenPresence>());

    await expectLater(
      service({'conversation': null}).start('u2'),
      invalidResponse,
    );
  });

  test('messages sends cursor and parses root fields', () async {
    final page = await service({
      'messages': {
        'items': [
          message(),
          message(id: 'm2', content: null, deletedBy: 'Author'),
          message(id: 'm3', content: chatStickerId, type: 'Sticker'),
        ],
        'nextCursor': 'm0',
        'hasNextPage': true,
      },
      'otherUser': user('u2'),
      'otherUserPresence': {'hidden': true},
      'otherUserLastReadAt': '2026-11-18T09:30:00.000Z',
    }).messages('c1', cursor: 'm9', limit: 10);

    final request = requests.single;
    expect(request.url.path, '/chat/conversations/c1/messages');
    expect(request.url.queryParameters, {'limit': '10', 'cursor': 'm9'});
    expect(page.items.map((m) => m.id), ['m1', 'm2', 'm3']);
    expect(page.items[0].content, 'hello');
    expect(page.items[1].content, isNull);
    expect(page.items[1].deletedBy, ChatDeletedBy.author);
    expect(page.items[2].type, ChatMessageType.sticker);
    expect(page.nextCursor, 'm0');
    expect(page.hasNextPage, isTrue);
    expect(page.otherUser?.id, 'u2');
    expect(page.otherUserPresence, isA<HiddenPresence>());
    expect(
      page.otherUserLastReadAt,
      DateTime.utc(2026, 11, 18, 9, 30).toLocal(),
    );
  });

  test('messages omits cursor and tolerates removed other user', () async {
    final page = await service({
      'messages': {'items': [], 'nextCursor': null, 'hasNextPage': false},
      'otherUser': null,
      'otherUserPresence': null,
      'otherUserLastReadAt': null,
    }).messages('c1');

    expect(requests.single.url.queryParameters, {'limit': '30'});
    expect(page.items, isEmpty);
    expect(page.otherUser, isNull);
    expect(page.otherUserPresence, isA<HiddenPresence>());
    expect(page.otherUserLastReadAt, isNull);
  });

  test('messages rejects malformed envelopes', () async {
    for (final response in [
      <String, dynamic>{},
      {'messages': []},
      {
        'messages': {'items': 'nope'},
      },
      {
        'messages': {
          'items': [
            {'id': 'm1'},
          ],
        },
      },
    ]) {
      await expectLater(service(response).messages('c1'), invalidResponse);
    }
  });

  test('send posts type and content', () async {
    final sent = await service({
      'message': message(content: chatStickerId, type: 'Sticker'),
    }).send('c1', type: ChatMessageType.sticker, content: chatStickerId);

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/chat/conversations/c1/messages');
    expect(jsonDecode(request.body), {
      'type': 'Sticker',
      'content': chatStickerId,
    });
    expect(sent.type, ChatMessageType.sticker);

    requests.clear();
    await service({'message': message()})
        .send('c1', type: ChatMessageType.text, content: 'hello');
    expect(jsonDecode(requests.single.body), {
      'type': 'Text',
      'content': 'hello',
    });

    await expectLater(
      service({
        'message': {'id': 1},
      }).send('c1', type: ChatMessageType.text, content: 'hello'),
      invalidResponse,
    );
  });

  test('send refuses image messages', () {
    expect(
      () =>
          service({'message': message()})
              .send('c1', type: ChatMessageType.image, content: 'x'),
      throwsArgumentError,
    );
    expect(requests, isEmpty);
  });

  test('sendImage uploads multipart and parses the image message', () async {
    final sent = await service({
      'message': {
        ...message(content: 'https://cdn.example.test/a.webp', type: 'Image'),
        'imageWidth': 800,
        'imageHeight': 600,
      },
    }).sendImage('c1', [1, 2, 3], filename: 'a.png', mimeType: 'image/png');

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/chat/conversations/c1/images');
    expect(request.headers['content-type'], startsWith('multipart/form-data'));
    final body = latin1.decode(request.bodyBytes);
    expect(body, contains('name="file"; filename="a.png"'));
    expect(body, contains('content-type: image/png'));
    expect(sent.type, ChatMessageType.image);
    expect(sent.content, 'https://cdn.example.test/a.webp');
    expect(sent.imageWidth, 800);
    expect(sent.imageHeight, 600);

    await expectLater(
      service({
        'message': {'id': 1},
      }).sendImage('c1', [1], filename: 'a.png'),
      invalidResponse,
    );
  });

  test('delete and markRead hit the right endpoints', () async {
    final deleted = await service({
      'message': message(content: null, deletedBy: 'Author'),
    }).delete('m1');
    expect(requests.single.method, 'DELETE');
    expect(requests.single.url.path, '/chat/messages/m1');
    expect(deleted.isDeleted, isTrue);

    requests.clear();
    await service({'success': true}).markRead('c1');
    expect(requests.single.method, 'POST');
    expect(requests.single.url.path, '/chat/conversations/c1/read');
  });
}
