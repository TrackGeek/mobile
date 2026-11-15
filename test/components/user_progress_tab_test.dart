import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackgeek/app/api_config.dart';
import 'package:trackgeek/components/media/progress_card.dart';
import 'package:trackgeek/components/user/progress_tab.dart';
import 'package:trackgeek/controllers/session_controller.dart';
import 'package:trackgeek/l10n/l10n_context.dart';
import 'package:trackgeek/models/media_type.dart';
import 'package:trackgeek/services/api_client.dart';
import 'package:trackgeek/services/auth_service.dart';
import 'package:trackgeek/services/progress_service.dart';

import '../helpers/test_l10n.dart';

void main() {
  for (final type in [MediaType.manga, MediaType.tv]) {
    for (final viewerId in ['user', 'other', null]) {
      testWidgets('${type.name} progress edit controls for viewer $viewerId', (
        tester,
      ) async {
        var current = 2;
        var writes = 0;
        var navigations = 0;
        final isOwner = viewerId == 'user';
        var progressLoads = 0;
        final api = ApiClient(
          config: ApiConfig(baseUrl: 'https://api.example.test'),
          client: MockClient((request) async {
            if (request.url.path.endsWith('/auth/get-session')) {
              return http.Response(
                jsonEncode({
                  'user': viewerId == null ? null : {'id': viewerId},
                }),
                200,
              );
            }
            if (request.url.path.endsWith('/${type.slug}/progress/filters')) {
              return http.Response(jsonEncode({'filters': {}}), 200);
            }
            if (request.method == 'POST' &&
                request.url.path.endsWith(
                  '/${type.slug}/${type == MediaType.tv ? 'episode/watch' : 'progress'}',
                )) {
              current++;
              writes++;
              return http.Response('{}', 200);
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/${type.slug}/progress/')) {
              progressLoads++;
              return http.Response(
                jsonEncode({
                  (type == MediaType.manga
                      ? 'mangaProgresses'
                      : 'tvShowProgresses'): {
                    'items': [
                      {
                        'status': type == MediaType.manga
                            ? 'Reading'
                            : 'Watching',
                        'chaptersRead': current,
                        'episodeProgress': {
                          'current': current,
                          'total': 10,
                          'next': {
                            'seasonNumber': 1,
                            'episodeNumber': current + 1,
                          },
                        },
                        type.detailEnvelope: {
                          'id': 'internal',
                          'anilistId': 20,
                          'tmdbId': 20,
                          'title': 'Example',
                          'year': 2026,
                          'numberOfChapters': 10,
                        },
                      },
                    ],
                    'total': 1,
                    'pages': 1,
                    'inPage': 1,
                    'itemsInPage': 1,
                    'itemsPerPage': 20,
                  },
                }),
                200,
              );
            }
            return http.Response('{}', 404);
          }),
        );
        addTearDown(api.close);
        final progress = ProgressService(api);
        addTearDown(progress.dispose);
        final session = SessionController(AuthService(api));
        addTearDown(session.dispose);
        await session.refresh();
        final l10n = await testL10n();

        await tester.pumpWidget(
          L10nScope(
            localizations: l10n,
            child: MaterialApp(
              home: Scaffold(
                body: UserProgressTab(
                  userId: 'user',
                  session: session,
                  progress: progress,
                  contentType: type,
                  onOpenMedia: (_, _) => navigations++,
                  onContentTypeChange: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ProgressCard), findsOneWidget);
        expect(find.text('2026'), findsOneWidget);
        expect(find.text('2/10'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);

        final increment = find.descendant(
          of: find.byType(ProgressCard),
          matching: find.byType(IconButton),
        );
        if (!isOwner) {
          expect(increment, findsNothing);
          await tester.tap(find.text('Example'));
          expect(navigations, 1);
          expect(writes, 0);
          expect(progressLoads, 1);
          expect(tester.takeException(), isNull);
          return;
        }
        expect(increment, findsOneWidget);
        await tester.tap(increment);
        await tester.pumpAndSettle();

        expect(writes, 1);
        expect(navigations, 0);
        expect(progressLoads, 2);
        expect(find.text('3/10'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
