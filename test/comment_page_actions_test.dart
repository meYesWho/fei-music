import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/comment_models.dart';
import 'package:kgka_music_hl/ui/pages/comment_page.dart';

const _song = Song(id: 'song', hash: 'hash', title: '歌曲', artist: '歌手');
const _child = CommentItem(
  id: 'child',
  content: '回复原文',
  userName: '我的账号',
  userId: '123',
);
const _root = CommentItem(
  id: 'root',
  content: '主评论',
  userName: '楼主',
  userId: '999',
  childrenId: 'resource',
  firstReply: _child,
  replyCount: 3,
);

class _Auth extends ChangeNotifier implements AuthController {
  @override
  LoginSession? session = const LoginSession(userId: '123', token: 'test');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Service implements MusicCommentService, CommentWriteService {
  int loads = 0, replyLoads = 0;
  CommentItem? target;
  CommentItem? floor;
  String? text;
  String? deleted;
  final pendingLists = <Completer<CommentPageData>>[];
  @override
  List<CommentTab> get tabs => const [CommentTab(CommentKind.hot, '热门')];
  @override
  Future<CommentPageData> fetchComments({
    required Song song,
    required CommentKind kind,
    required int page,
    required int pageSize,
  }) async {
    loads++;
    if (pendingLists.isNotEmpty) return pendingLists.removeAt(0).future;
    return const CommentPageData(
      comments: [_root],
      total: 1,
      page: 1,
      pageSize: 20,
    );
  }

  @override
  Future<List<CommentItem>> fetchReplies({
    required Song song,
    required CommentItem comment,
    required int page,
    required int pageSize,
  }) async {
    replyLoads++;
    return deleted == null ? [_child] : [];
  }

  @override
  Future<void> sendReply({
    required Song song,
    required CommentItem root,
    CommentItem? reply,
    required LoginSession session,
    required String content,
  }) async {
    floor = root;
    target = reply;
    text = content;
  }

  @override
  Future<void> deleteComment({
    required CommentItem root,
    required CommentItem comment,
    required LoginSession session,
  }) async {
    floor = root;
    deleted = comment.id;
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets('older refresh cannot replace a newer comment list', (
    tester,
  ) async {
    final service = _Service();
    final auth = _Auth();
    await tester.pumpWidget(
      MaterialApp(
        home: CommentPage(song: _song, auth: auth, service: service),
      ),
    );
    await tester.pumpAndSettle();
    final older = Completer<CommentPageData>();
    final newer = Completer<CommentPageData>();
    service.pendingLists.addAll([older, newer]);
    await tester.tap(find.byTooltip('刷新'));
    await tester.pump();
    await tester.tap(find.byTooltip('刷新'));
    await tester.pump();
    newer.complete(
      const CommentPageData(
        comments: [CommentItem(id: 'new', content: '最新列表')],
        total: 1,
        page: 1,
        pageSize: 20,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('最新列表'), findsOneWidget);
    older.complete(
      const CommentPageData(comments: [_root], total: 1, page: 1, pageSize: 20),
    );
    await tester.pumpAndSettle();
    expect(find.text('最新列表'), findsOneWidget);
    expect(find.text('主评论'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });

  testWidgets(
    'main and preview reply bind correct targets and refresh comments',
    (tester) async {
      final service = _Service();
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          home: CommentPage(song: _song, auth: auth, service: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('回复'), findsNWidgets(2));
      expect(find.text('删除'), findsOneWidget); // only own preview reply
      await tester.tap(find.text('回复').first);
      await tester.pumpAndSettle();
      expect(find.text('回复 @楼主'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '主评论回复');
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(service.floor?.id, 'root');
      expect(service.target, isNull);
      expect(service.text, '主评论回复');
      expect(service.loads, 2);
      await tester.tap(find.text('回复').last);
      await tester.pumpAndSettle();
      expect(find.text('回复 @我的账号'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '楼中楼回复');
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(service.floor?.id, 'root');
      expect(service.target?.id, 'child');
      expect(service.loads, 3);
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );
  testWidgets(
    'reply sheet deletion confirms and reloads only after deletion succeeds',
    (tester) async {
      final service = _Service();
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          home: CommentPage(song: _song, auth: auth, service: service),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('查看全部 3 条回复 ›'));
      await tester.pumpAndSettle();
      expect(service.replyLoads, 1);
      await tester.tap(find.text('删除').last);
      await tester.pumpAndSettle();
      expect(find.text('删除这条评论？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(service.deleted, isNull);
      await tester.tap(find.text('删除').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();
      expect(service.deleted, 'child');
      expect(service.floor?.id, 'root');
      expect(service.replyLoads, 2);
      expect(find.text('暂无回复'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );
  testWidgets('logged out accounts cannot open reply composer', (tester) async {
    final service = _Service();
    final auth = _Auth()..session = null;
    await tester.pumpWidget(
      MaterialApp(
        home: CommentPage(song: _song, auth: auth, service: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsNothing);
    await tester.tap(find.text('回复').first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(service.text, isNull);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
}
