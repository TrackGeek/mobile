import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackgeek/components/feed/feed_title.dart';
import 'package:trackgeek/l10n/l10n_context.dart';
import 'package:trackgeek/l10n/trackgeek_localizations.dart';

void main() {
  late TrackGeekLocalizations l10n;

  setUp(() async {
    l10n = await TrackGeekLocalizations.load(
      const Locale('en', 'US'),
      read: (path) => File(path).readAsString(),
    );
  });

  tearDown(() => l10n.dispose());

  testWidgets('only highlighted names open their destination', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      L10nScope(
        localizations: l10n,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 220,
              child: FeedTitle(
                titleKey: 'feed:addedToList',
                values: const {'content': 'A long media title across lines'},
                onLinkTap: () => taps++,
              ),
            ),
          ),
        ),
      ),
    );

    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(FeedTitle),
        matching: find.byType(RichText),
      ),
    );
    expect(
      paragraph.text.toPlainText(),
      'Added A long media title across lines to a list',
    );
    final titleBoxes = paragraph.getBoxesForSelection(
      const TextSelection(baseOffset: 6, extentOffset: 36),
    );
    expect(titleBoxes.length, greaterThan(1));
    for (final box in titleBoxes) {
      await tester.tapAt(paragraph.localToGlobal(box.toRect().center));
    }
    expect(taps, titleBoxes.length);

    final prefixBox = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 5),
        )
        .single;
    await tester.tapAt(paragraph.localToGlobal(prefixBox.toRect().center));
    expect(taps, titleBoxes.length);
    expect(tester.takeException(), isNull);
  });
}
