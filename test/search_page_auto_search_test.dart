import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:kgka_music_hl/ui/pages/search_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Request {
  _Request(this.keywords, this.page, this.kind);
  final String keywords;
  final int page;
  final String kind;
  final result = Completer<List<Song>>();
}

class _Api implements MusicApi {
  final requests = <_Request>[];
  final albumKeywords = <String>[];
  final artistKeywords = <String>[];

  @override
  Future<List<SearchHotCategory>> searchHotKeywords() async => [];

  @override
  Future<List<String>> searchSuggest(String keywords) async => [];

  @override
  Future<List<Song>> searchSongs(
    String keywords, {
    int page = 1,
    int pageSize = 30,
  }) {
    final request = _Request(keywords, page, 'kugou');
    requests.add(request);
    return request.result.future;
  }

  @override
  Future<List<Song>> searchNetEaseSongs(
    String keywords, {
    int limit = 30,
    int offset = 0,
  }) {
    final request = _Request(keywords, offset ~/ limit + 1, 'netease');
    requests.add(request);
    return request.result.future;
  }

  @override
  Future<List<ArtistAlbum>> searchAlbums(
    String keywords, {
    int page = 1,
    int pageSize = 30,
  }) async {
    albumKeywords.add(keywords);
    return [const ArtistAlbum(id: 'album', name: 'Album Result')];
  }

  @override
  Future<List<ArtistRef>> searchArtists(
    String keywords, {
    int page = 1,
    int pageSize = 30,
  }) async {
    artistKeywords.add(keywords);
    return [const ArtistRef(id: 'artist', name: 'Artist Result')];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements AuthController {
  @override
  bool isLiked(Song song) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  @override
  bool get isPlaying => false;

  @override
  Song? get currentSong => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Song _song(String title) =>
    Song(id: title, hash: title, title: title, artist: 'Artist');

Future<_Api> _openSearch(
  WidgetTester tester, {
  bool carMode = false,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final theme = ThemeController();
  if (carMode) await theme.setCarModeEnabled(true);
  tester.view.physicalSize = carMode
      ? const Size(1100, 600)
      : const Size(375, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _Api();
  final auth = _Auth();
  final player = _Player();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
    player.dispose();
    theme.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: SearchPage(api: api, auth: auth, player: player),
    ),
  );
  await tester.pump();
  return api;
}

Future<void> _typeAndWait(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('tabs fit large text and reduced motion at $brightness', (
      tester,
    ) async {
      await _openSearch(
        tester,
        brightness: brightness,
        textScale: 2.5,
        reduceMotion: true,
      );
      tester.view.physicalSize = const Size(320, 800);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TabBar>(find.byType(TabBar))
            .controller!
            .animationDuration,
        Duration.zero,
      );
      await tester.tap(find.text('歌手'));
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('type tabs swipe both ways before searching', (tester) async {
    await _openSearch(tester);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('MV'), findsNothing);
    await tester.drag(find.byType(TabBarView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1);
    await tester.drag(find.byType(TabBarView), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'type tabs sync taps and swipes while retaining results per platform',
    (tester) async {
      final api = await _openSearch(tester);
      await _typeAndWait(tester, 'music');
      api.requests.single.result.complete([_song('Song Result')]);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(TabBarView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.text('Album Result'), findsOneWidget);
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1);
      await tester.drag(find.byType(TabBarView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.text('Artist Result'), findsOneWidget);
      await tester.tap(find.text('单曲'));
      await tester.pumpAndSettle();
      expect(find.text('Song Result'), findsOneWidget);
      expect(api.requests.length, 1);
      await tester.tap(find.text('专辑'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('网易云'));
      await tester.pump();
      api.requests.last.result.complete([_song('NetEase Result')]);
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);
      expect(find.text('NetEase Result'), findsOneWidget);
      await tester.tap(find.text('酷狗'));
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1);
      expect(find.text('Album Result'), findsOneWidget);
      expect(api.albumKeywords, ['music']);
      expect(api.artistKeywords, ['music']);
      expect(tester.takeException(), isNull);
    },
  );

  for (final carMode in [false, true]) {
    testWidgets('typing debounces results and keeps focus (car: $carMode)', (
      tester,
    ) async {
      final api = await _openSearch(tester, carMode: carMode);
      await tester.enterText(find.byType(TextField), 'n');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(find.byType(TextField), 'night');
      await tester.pump(const Duration(milliseconds: 299));
      expect(api.requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(api.requests.map((r) => r.keywords), ['night']);
      api.requests.single.result.complete([_song('Night Result')]);
      await tester.pump();
      expect(find.text('Night Result'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      // A cursor move does not re-query the same text.
      tester.widget<TextField>(find.byType(TextField)).controller!.selection =
          const TextSelection.collapsed(offset: 0);
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.requests, hasLength(1));
    });
  }

  testWidgets('old success cannot enter a repeated query after editing', (
    tester,
  ) async {
    final api = await _openSearch(tester);
    await _typeAndWait(tester, 'first');
    await tester.enterText(find.byType(TextField), 'second');
    await tester.enterText(find.byType(TextField), 'first');
    api.requests.first.result.complete([_song('Stale Result')]);
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.requests, hasLength(2));
    expect(find.text('Stale Result'), findsNothing);
    api.requests.last.result.complete([_song('Fresh Result')]);
    await tester.pump();
    expect(find.text('Fresh Result'), findsOneWidget);
    expect(find.text('Stale Result'), findsNothing);
  });

  testWidgets('old failure cannot replace the latest successful results', (
    tester,
  ) async {
    final api = await _openSearch(tester);
    await _typeAndWait(tester, 'old');
    await _typeAndWait(tester, 'new');
    api.requests.last.result.complete([_song('Latest Result')]);
    await tester.pump();
    api.requests.first.result.completeError(StateError('old failed'));
    await tester.pump();
    expect(find.text('Latest Result'), findsOneWidget);
    expect(find.text('搜索暂时失败，请重试'), findsNothing);
  });

  testWidgets(
    'clearing cancels pending search and invalidates in-flight work',
    (tester) async {
      final api = await _openSearch(tester);
      await tester.enterText(find.byType(TextField), 'pending');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.requests, isEmpty);
      await _typeAndWait(tester, 'same');
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      api.requests.first.result.complete([_song('Cleared Result')]);
      await tester.pump();
      expect(find.byType(TabBarView), findsOneWidget);
      expect(find.text('Cleared Result'), findsNothing);
      await _typeAndWait(tester, 'same');
      expect(api.requests, hasLength(2));
      api.requests.last.result.complete([_song('Reloaded Result')]);
      await tester.pump();
      expect(find.text('Reloaded Result'), findsOneWidget);
      expect(find.text('Cleared Result'), findsNothing);
    },
  );

  testWidgets(
    'keyboard submission searches immediately without duplicate timer',
    (tester) async {
      final api = await _openSearch(tester);
      await tester.enterText(find.byType(TextField), '  immediate  ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(api.requests.single.keywords, 'immediate');
      api.requests.single.result.complete([_song('Immediate Result')]);
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.requests, hasLength(1));
      expect(find.text('Immediate Result'), findsOneWidget);
    },
  );

  testWidgets('platform switch uses current input after debounce', (
    tester,
  ) async {
    final api = await _openSearch(tester);
    await _typeAndWait(tester, 'old');
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump();
    await tester.tap(find.text('网易云'));
    expect(api.requests, hasLength(1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.requests.last.keywords, 'new');
    expect(api.requests.last.kind, 'netease');
    api.requests.last.result.complete([_song('NetEase Result')]);
    api.requests.first.result.complete([_song('Old Kugou Result')]);
    await tester.pump();
    expect(find.text('NetEase Result'), findsOneWidget);
    expect(find.text('Old Kugou Result'), findsNothing);
  });

  testWidgets('dispose cancels pending timers and ignores late responses', (
    tester,
  ) async {
    final api = await _openSearch(tester);
    await _typeAndWait(tester, 'in flight');
    await tester.enterText(find.byType(TextField), 'pending');
    await tester.pumpWidget(const SizedBox());
    api.requests.first.result.complete([_song('Late Result')]);
    await tester.pump(const Duration(milliseconds: 350));
    expect(api.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected album tab searches new input automatically', (
    tester,
  ) async {
    final api = await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'album term');
    await tester.pump();
    await tester.tap(find.text('专辑'));
    expect(api.albumKeywords, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(api.albumKeywords, ['album term']);
    expect(find.text('Album Result'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('auto results keep pagination and editing restarts at page one', (
    tester,
  ) async {
    final api = await _openSearch(tester);
    await _typeAndWait(tester, 'paged');
    api.requests.single.result.complete([
      for (var i = 0; i < 30; i++) _song('Page One $i'),
    ]);
    await tester.pump();
    final list = find.descendant(
      of: find.byType(PageView),
      matching: find.byType(ListView),
    );
    final scrollable = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    tester
        .state<ScrollableState>(scrollable)
        .position
        .jumpTo(
          tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
        );
    await tester.pump();
    expect(api.requests.last.page, 2);
    expect(api.requests.last.keywords, 'paged');
    await _typeAndWait(tester, 'replacement');
    expect(api.requests.last.page, 1);
    expect(api.requests.last.keywords, 'replacement');
    api.requests[1].result.complete([_song('Stale Page Two')]);
    api.requests.last.result.complete([_song('Replacement Result')]);
    await tester.pump();
    expect(find.text('Replacement Result'), findsOneWidget);
    expect(find.text('Stale Page Two'), findsNothing);
  });
}
