import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackgeek/app/api_config.dart';
import 'package:trackgeek/models/api_exception.dart';
import 'package:trackgeek/services/api_client.dart';
import 'package:trackgeek/services/report_service.dart';

void main() {
  final requests = <http.Request>[];

  ReportService service(Object? response, {int status = 200}) {
    final api = ApiClient(
      config: ApiConfig(baseUrl: 'https://api.example.test'),
      client: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(utf8.encode(jsonEncode(response)), status);
      }),
    );
    addTearDown(api.close);
    return ReportService(api);
  }

  setUp(requests.clear);

  test('report posts mapped target, reason and trimmed details', () async {
    await service({'success': true}).report(
      targetType: ReportTargetType.message,
      targetId: 'm1',
      reason: ReportReason.hateSpeech,
      details: '  rude words  ',
    );

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/report');
    expect(jsonDecode(request.body), {
      'targetType': 'Message',
      'targetId': 'm1',
      'reason': 'HateSpeech',
      'details': 'rude words',
    });
  });

  test('report omits blank details and maps every enum', () async {
    const targets = {
      ReportTargetType.user: 'User',
      ReportTargetType.message: 'Message',
      ReportTargetType.comment: 'Comment',
    };
    const reasons = {
      ReportReason.spam: 'Spam',
      ReportReason.harassment: 'Harassment',
      ReportReason.hateSpeech: 'HateSpeech',
      ReportReason.inappropriate: 'Inappropriate',
      ReportReason.other: 'Other',
    };
    for (final target in targets.entries) {
      for (final reason in reasons.entries) {
        requests.clear();
        await service({'success': true}).report(
          targetType: target.key,
          targetId: 'x',
          reason: reason.key,
          details: '   ',
        );
        expect(jsonDecode(requests.single.body), {
          'targetType': target.value,
          'targetId': 'x',
          'reason': reason.value,
        });
      }
    }
  });

  test('report surfaces the server error code', () async {
    await expectLater(
      service({'code': 'REPORT_ALREADY_EXISTS'}, status: 409).report(
        targetType: ReportTargetType.comment,
        targetId: 'c1',
        reason: ReportReason.spam,
      ),
      throwsA(
        isA<ApiException>().having(
          (e) => e.serverCode,
          'serverCode',
          'REPORT_ALREADY_EXISTS',
        ),
      ),
    );
  });
}
