import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackgeek/components/details/more_options_trigger.dart';
import 'package:trackgeek/l10n/l10n_context.dart';
import 'package:trackgeek/l10n/trackgeek_localizations.dart';
import 'package:trackgeek/styles/tg_theme.dart';

void main() {
  late TrackGeekLocalizations l10n;

  setUp(() async {
    l10n = await TrackGeekLocalizations.load(
      const Locale('en', 'US'),
      read: (path) => File(path).readAsString(),
    );
  });

  tearDown(() => l10n.dispose());

  testWidgets('status badge updates and fits narrow screens with large text', (
    tester,
  ) async {
    var taps = 0;
    for (final status in [
      'Paused',
      'Dropped',
      'Replaying',
      'Rewatching',
      'Rereading',
      'Planning',
      'Completed',
      null,
    ]) {
      await tester.pumpWidget(
        L10nScope(
          localizations: l10n,
          child: MaterialApp(
            theme: trackGeekTheme(),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: SizedBox(
                  width: 220,
                  child: MoreOptionsTrigger(
                    status: status,
                    onPressed: () => taps++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final hasBadge =
          status != null && status != 'Planning' && status != 'Completed';
      expect(
        find.text('• $status', findRichText: true),
        hasBadge ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.byType(TextButton));
      expect(tester.takeException(), isNull);
    }
    expect(taps, 8);
  });
}
