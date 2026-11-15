import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackgeek/components/media/youtube_video_player.dart';
import 'package:trackgeek/components/media/zoomable_image.dart';
import 'package:trackgeek/l10n/l10n_context.dart';
import 'package:trackgeek/models/gallery_item.dart';
import 'package:trackgeek/pages/media_gallery_page.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../helpers/test_l10n.dart';

void main() {
  testWidgets('YouTube gallery defers player creation and keeps image paging', (
    tester,
  ) async {
    await tester.pumpWidget(
      L10nScope(
        localizations: await testL10n(),
        child: const MaterialApp(
          home: MediaGalleryPage(
            title: 'Gallery',
            items: [
              GalleryItem(url: '', videoUrl: 'https://youtu.be/dQw4w9WgXcQ'),
              GalleryItem(url: ''),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(YoutubeVideoPlayer), findsOneWidget);
    expect(find.byType(YoutubePlayer), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byType(ZoomableImage), findsOneWidget);
    for (final player in tester.widgetList<YoutubeVideoPlayer>(
      find.byType(YoutubeVideoPlayer),
    )) {
      expect(player.active, isFalse);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Twitch gallery retains external playback', (tester) async {
    await tester.pumpWidget(
      L10nScope(
        localizations: await testL10n(),
        child: const MaterialApp(
          home: MediaGalleryPage(
            title: 'Gallery',
            items: [
              GalleryItem(
                url: '',
                videoUrl: 'https://www.twitch.tv/videos/123456',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Twitch'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(YoutubeVideoPlayer), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
