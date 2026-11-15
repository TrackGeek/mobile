import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackgeek/app/api_config.dart';
import 'package:trackgeek/components/settings/preferences_section.dart';
import 'package:trackgeek/controllers/session_controller.dart';
import 'package:trackgeek/l10n/l10n_context.dart';
import 'package:trackgeek/l10n/trackgeek_localizations.dart';
import 'package:trackgeek/services/api_client.dart';
import 'package:trackgeek/services/auth_service.dart';
import 'package:trackgeek/services/settings_service.dart';
import 'package:trackgeek/styles/tg_theme.dart';

void main() {
  late TrackGeekLocalizations l10n;

  setUp(() async {
    l10n = await TrackGeekLocalizations.load(
      const Locale('en', 'US'),
      read: (path) => File(path).readAsString(),
    );
  });

  for (final fails in [false, true]) {
    testWidgets(
      fails
          ? 'failed preference save keeps previous title language'
          : 'title picker saves account preference and displays selection',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var language = 'romaji';
        final patches = <Map<String, dynamic>>[];
        final api = ApiClient(
          config: ApiConfig(baseUrl: 'https://api.example.test'),
          client: MockClient((request) async {
            if (request.method == 'PATCH') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              patches.add(body);
              if (fails) return http.Response('{}', 500);
              language = body['animeMangaTitleLanguage'] as String;
              return http.Response('{}', 200);
            }
            return http.Response(
              jsonEncode({
                'user': {
                  'id': 'reader',
                  'name': 'Reader',
                  'email': 'reader@example.test',
                  'profile': {
                    'language': 'en-US',
                    'timezone': 'Europe/Lisbon',
                    'animeMangaTitleLanguage': language,
                    'contentTypes': ['Anime', 'Manga'],
                  },
                },
              }),
              200,
            );
          }),
        );
        addTearDown(api.close);
        final session = SessionController(AuthService(api));
        addTearDown(session.dispose);
        await session.refresh();
        await tester.pumpWidget(
          L10nScope(
            localizations: l10n,
            child: MaterialApp(
              theme: trackGeekTheme(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: PreferencesSection(
                    session: session,
                    settings: SettingsService(api),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Romaji'));
        await tester.pumpAndSettle();
        expect(find.text('English'), findsNWidgets(2));
        await tester.tap(find.text('Native Japanese'));
        await tester.pumpAndSettle();
        expect(patches, [
          {'animeMangaTitleLanguage': 'native'},
        ]);
        expect(
          session.user?.animeMangaTitleLanguage,
          fails ? 'romaji' : 'native',
        );
        expect(find.text(fails ? 'Romaji' : 'Native Japanese'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
