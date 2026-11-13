import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/controllers/theme_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/ui/pages/audiobook_search_page.dart';
import 'package:kgka_music_hl/ui/pages/audiobook_library_page.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/controllers/player_controller.dart';
import 'package:kgka_music_hl/services/audiobook_service.dart';
import 'package:kgka_music_hl/ui/pages/audiobook_page.dart';

class Service implements AudiobookService {
  final sections = <String>[];
  List<AudiobookTag> tagValues = [];
  final libraryTags = <int>[];
  final queries = <String, Completer<AudiobookPageData>>{};
  final libraryRequests = <(int, Completer<AudiobookPageData>)>[];
  @override
  Future<AudiobookPageData> search(
    String keyword, {
    int page = 1,
    int pageSize = 20,
  }) => (queries[keyword] = Completer<AudiobookPageData>()).future;
  @override
  Future<List<AudiobookTag>> tags() async => tagValues;
  @override
  Future<AudiobookPageData> freeLibrary({
    int tagId = 906,
    int sort = 0,
    int gender = 0,
    int status = 0,
    int page = 1,
    int pageSize = 20,
  }) {
    final result = Completer<AudiobookPageData>();
    libraryRequests.add((sort, result));
    libraryTags.add(tagId);
    return result.future;
  }

  @override
  Future<List<Audiobook>> homeSection(String section) async {
    sections.add(section);
    return [Audiobook(id: section, title: '$section book')];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Player extends ChangeNotifier implements PlayerController {
  @override
  AudiobookPlaybackSession? get audiobookSession => null;
  @override
  bool get isPlaying => false;
  @override
  Song? get currentSong => null;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Auth extends ChangeNotifier implements AuthController {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ThemeController();
  });
  testWidgets(
    'search ignores stale responses and clear cancels pending results',
    (tester) async {
      final service = Service();
      await tester.pumpWidget(
        MaterialApp(
          home: AudiobookSearchPage(
            service: service,
            player: Player(),
            auth: Auth(),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '旧书');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), '新作者');
      await tester.pump(const Duration(milliseconds: 400));
      service.queries['新作者']!.complete(
        const AudiobookPageData(
          books: [Audiobook(id: 'new', title: '新结果')],
          hasMore: false,
        ),
      );
      await tester.pump();
      service.queries['旧书']!.complete(
        const AudiobookPageData(
          books: [Audiobook(id: 'old', title: '过时结果')],
          hasMore: false,
        ),
      );
      await tester.pump();
      expect(find.text('新结果'), findsOneWidget);
      expect(find.text('过时结果'), findsNothing);
      await tester.tap(find.byTooltip('清空搜索'));
      await tester.pump();
      expect(find.text('新结果'), findsNothing);
      expect(find.text('输入书名或作者，发现想听的故事'), findsOneWidget);
    },
  );
  testWidgets('library filter changes discard the previous request', (
    tester,
  ) async {
    final service = Service();
    await tester.pumpWidget(
      MaterialApp(
        home: AudiobookLibraryPage(
          service: service,
          player: Player(),
          auth: Auth(),
        ),
      ),
    );
    await tester.pump();
    // 筛选入口是胶囊，点击后从底部弹出选项。
    await tester.tap(find.text('默认'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('播放量').last);
    await tester.pump();
    expect(service.libraryRequests.map((r) => r.$1), [0, 1]);
    service.libraryRequests.last.$2.complete(
      const AudiobookPageData(
        books: [Audiobook(id: 'new', title: '热门书')],
        hasMore: false,
      ),
    );
    service.libraryRequests.first.$2.complete(
      const AudiobookPageData(
        books: [Audiobook(id: 'old', title: '旧筛选')],
        hasMore: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('热门书'), findsOneWidget);
    expect(find.text('旧筛选'), findsNothing);
  });
  for (final size in [const Size(375, 812), const Size(812, 375)]) {
    testWidgets('library categories scroll within safe bounds at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
      addTearDown(tester.view.resetPadding);
      final service = Service()
        ..tagValues = List.generate(
          40,
          (i) => AudiobookTag(id: 1000 + i, name: '分类$i'),
        );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: AudiobookLibraryPage(
            service: service,
            player: Player(),
            auth: Auth(),
          ),
        ),
      );
      service.libraryRequests.first.$2.complete(
        const AudiobookPageData(books: [], hasMore: false),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final scrollable = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('分类39'),
        200,
        scrollable: scrollable.last,
      );
      await tester.pumpAndSettle();
      final option = tester.getRect(find.text('分类39'));
      expect(option.bottom, lessThanOrEqualTo(size.height - 24));
      await tester.tap(find.text('分类39'));
      await tester.pump();
      expect(service.libraryTags.last, 1039);
      service.libraryRequests.last.$2.complete(
        const AudiobookPageData(books: [], hasMore: false),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('分类39'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('home exposes library search and all four independent sections', (
    tester,
  ) async {
    final service = Service();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              AudiobookSection(
                service: service,
                player: Player(),
                auth: Auth(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('免费听书库'), findsOneWidget);
    // 搜索入口已并入「免费听书库」卡片，只保留图标按钮，不再有独立文案。
    expect(find.byIcon(Icons.search_rounded), findsWidgets);
    expect(service.sections, ['rank', 'daily', 'week', 'vip']);
    expect(find.text('每日推荐'), findsOneWidget);
  });
}
