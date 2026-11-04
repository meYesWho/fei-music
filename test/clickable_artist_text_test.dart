import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/ui/widgets/clickable_artist_text.dart';

void main() {
  testWidgets('plain artist text fits narrow space and owns its tap', (
    tester,
  ) async {
    var artistTaps = 0;
    var rowTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () {
                rowTaps++;
              },
              child: SizedBox(
                width: 150,
                child: ClickableArtistText(
                  song: const Song(
                    id: 'test',
                    hash: 'test',
                    title: 'test',
                    artist: '一位名字非常长的歌手 / 另一位歌手',
                  ),
                  onTap: () {
                    artistTaps++;
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('一位名字非常长的歌手 / 另一位歌手'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(find.text('查看'), findsNothing);
    expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.byType(Ink), findsNothing);
    expect(find.byTooltip('查看歌手'), findsOneWidget);
    expect(find.bySemanticsLabel('查看歌手：一位名字非常长的歌手 / 另一位歌手'), findsOneWidget);
    await tester.tap(find.byType(ClickableArtistText));
    await tester.pump();
    expect(artistTaps, 1);
    expect(rowTaps, 0);
    expect(tester.takeException(), isNull);
  });
}
