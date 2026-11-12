import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/comment_models.dart';
import 'package:kgka_music_hl/services/kugou_comment_service.dart';

void main() {
  const song = Song(id: 'song', hash: 'hash', title: '歌曲', artist: '歌手');
  const root = CommentItem(
    id: 'root',
    content: '原文',
    userName: '楼主',
    childrenId: 'resource',
  );
  const session = LoginSession(userId: '123', token: 'test-token');
  test('reply binds root and nested target and encodes quoted text', () async {
    final requests = <http.Request>[];
    final service = KugouCommentService(
      client: MockClient((request) async {
        requests.add(request);
        return _response('{"status":1,"error_code":0}', 200);
      }),
    );
    await service.sendReply(
      song: song,
      root: root,
      session: session,
      content: '你好 & 世界',
    );
    await service.sendReply(
      song: song,
      root: root,
      reply: const CommentItem(
        id: 'child',
        content: '回复内容//@楼主:原文',
        userName: '用户',
      ),
      session: session,
      content: '再回复',
    );
    final first = requests.first.url.queryParameters;
    expect(requests.first.method, 'POST');
    expect(requests.first.url.scheme, 'https');
    expect(requests.first.headers['x-router'], 'm.comment.service.kugou.com');
    expect(first['r'], 'commentsv2/reply');
    expect(first['childrenid'], 'resource');
    expect(first['tid'], 'root');
    expect(first['pid'], '0');
    expect(first['is_t'], '1');
    expect(first['kugouid'], '123');
    expect(first['clienttoken'], 'test-token');
    expect(first['key'], matches(RegExp(r'^[a-f0-9]{32}$')));
    expect(first['content'], '你好 & 世界//@楼主:原文');
    final nested = requests.last.url.queryParameters;
    expect(nested['tid'], 'root');
    expect(nested['pid'], 'child');
    expect(nested['is_t'], '0');
    expect(nested['content'], '再回复//@用户:回复内容');
    service.dispose();
  });
  test(
    'rejects missing login, empty content and missing resource locally',
    () async {
      var calls = 0;
      final service = KugouCommentService(
        client: MockClient((request) async {
          calls++;
          return _response('{"status":1}', 200);
        }),
      );
      for (final action in [
        () => service.sendReply(
          song: song,
          root: root,
          session: const LoginSession(sessionId: 'proxy'),
          content: '内容',
        ),
        () => service.sendReply(
          song: song,
          root: root,
          session: session,
          content: '  ',
        ),
        () => service.sendReply(
          song: song,
          root: const CommentItem(id: 'x', content: 'x'),
          session: session,
          content: '内容',
        ),
      ]) {
        await expectLater(action(), throwsA(isA<CommentException>()));
      }
      expect(calls, 0);
      service.dispose();
    },
  );
  test(
    'upstream business failures and ambiguous transport never retry',
    () async {
      for (final response in [
        http.Response.bytes(
          utf8.encode('{"status":0,"error_code":20028,"msg":"需要验证"}'),
          200,
        ),
        _response('{"status":1,"error_code":9}', 200),
        _response('{}', 200),
        _response('busy', 503),
      ]) {
        var calls = 0;
        final service = KugouCommentService(
          client: MockClient((request) async {
            calls++;
            return response;
          }),
        );
        await expectLater(
          service.sendReply(
            song: song,
            root: root,
            session: session,
            content: '内容',
          ),
          throwsA(isA<CommentException>()),
        );
        expect(calls, 1);
        service.dispose();
      }
      var calls = 0;
      final service = KugouCommentService(
        client: MockClient((request) async {
          calls++;
          throw http.ClientException('lost');
        }),
      );
      await expectLater(
        service.sendReply(
          song: song,
          root: root,
          session: session,
          content: '内容',
        ),
        throwsA(isA<CommentException>()),
      );
      expect(calls, 1);
      service.dispose();
    },
  );
  test(
    'delete checks ownership and uses root resource for nested reply',
    () async {
      final requests = <http.Request>[];
      final service = KugouCommentService(
        client: MockClient((request) async {
          requests.add(request);
          return _response('{"status":1,"error_code":0}', 200);
        }),
      );
      const own = CommentItem(
        id: 'child',
        content: '内容',
        userId: '123',
        childrenId: 'wrong',
      );
      await service.deleteComment(root: root, comment: own, session: session);
      final q = requests.single.url.queryParameters;
      expect(q['r'], 'commentsv2/delcomment');
      expect(q['cid'], 'child');
      expect(q['tid'], 'root');
      expect(q['childrenid'], 'resource');
      await expectLater(
        service.deleteComment(
          root: root,
          comment: const CommentItem(
            id: 'other',
            content: '他人的',
            userId: '456',
          ),
          session: session,
        ),
        throwsA(isA<CommentException>()),
      );
      expect(requests, hasLength(1));
      service.dispose();
    },
  );
  test('parses target metadata from live-shaped comments', () async {
    final service = KugouCommentService(
      client: MockClient(
        (request) async => _response(
          jsonEncode({
            'list': [
              {
                'id': 'root',
                'content': '原文',
                'special_child_id': 'resource',
                'code': 'pool',
                'user_id': '123',
                'replys': [
                  {'id': 'child', 'content': '回复', 'pid': 'parent'},
                ],
              },
            ],
          }),
          200,
        ),
      ),
    );
    final data = await service.fetchComments(
      song: song,
      kind: CommentKind.hot,
      page: 1,
      pageSize: 20,
    );
    expect(data.comments.single.code, 'pool');
    expect(data.comments.single.userId, '123');
    expect(data.comments.single.firstReply?.parentId, 'parent');
    service.dispose();
  });
}

http.Response _response(String body, int status) =>
    http.Response.bytes(utf8.encode(body), status);
