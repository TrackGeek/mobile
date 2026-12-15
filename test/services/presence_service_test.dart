import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackgeek/app/api_config.dart';
import 'package:trackgeek/models/api_exception.dart';
import 'package:trackgeek/models/presence.dart';
import 'package:trackgeek/services/api_client.dart';
import 'package:trackgeek/services/presence_service.dart';

void main() {
  final requests = <http.Request>[];

  PresenceService service(Object? response) {
    final api = ApiClient(
      config: ApiConfig(baseUrl: 'https://api.example.test'),
      client: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(utf8.encode(jsonEncode(response)), 200);
      }),
    );
    addTearDown(api.close);
    return PresenceService(api);
  }

  setUp(requests.clear);

  test('presences sends deduplicated ids and parses states', () async {
    final result = await service({
      'presences': {
        'a': {'status': 'online', 'lastSeenAt': null},
        'b': {'status': 'away', 'lastSeenAt': '2026-11-18T08:00:00.000Z'},
        'c': {'hidden': true},
        'd': {'status': 'unknown'},
      },
    }).presences(['a', 'b', 'a', 'c', 'd']);

    final request = requests.single;
    expect(request.method, 'GET');
    expect(request.url.path, '/presence');
    expect(request.url.queryParameters, {'userIds': 'a,b,c,d'});
    expect(result.keys, ['a', 'b', 'c']);
    expect(result['a'], const VisiblePresence(PresenceStatus.online));
    expect(
      result['b'],
      VisiblePresence(
        PresenceStatus.away,
        DateTime.utc(2026, 11, 18, 8).toLocal(),
      ),
    );
    expect(result['c'], isA<HiddenPresence>());
  });

  test('presences caps the request at maxIds', () async {
    await service({
      'presences': <String, dynamic>{},
    }).presences([for (var i = 0; i < PresenceService.maxIds + 20; i++) 'u$i']);
    expect(
      requests.single.url.queryParameters['userIds']!.split(','),
      hasLength(PresenceService.maxIds),
    );
  });

  test('presences skips the request for empty input', () async {
    final result = await service({}).presences(const []);
    expect(result, isEmpty);
    expect(requests, isEmpty);
  });

  test('presences rejects malformed envelopes', () async {
    for (final response in [
      <String, dynamic>{},
      {'presences': []},
    ]) {
      await expectLater(
        service(response).presences(['a']),
        throwsA(
          isA<ApiException>().having(
            (e) => e.failure,
            'failure',
            ApiFailure.invalidResponse,
          ),
        ),
      );
    }
  });
}
