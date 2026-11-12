import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/services/comment_models.dart';
import 'package:kgka_music_hl/ui/pages/comment_reply_composer.dart';

void main() {
  testWidgets('empty input blocked, failure retains draft, success closes', (
    tester,
  ) async {
    var calls = 0;
    var fail = true;
    String? sent;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCommentReplyComposer(
                context,
                targetName: '楼主',
                send: (text) async {
                  calls++;
                  if (fail) throw CommentException('接口失败');
                  sent = text;
                },
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送'));
    await tester.pump();
    expect(calls, 0);
    await tester.enterText(find.byType(TextField), '  我的回复  ');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('接口失败'), findsOneWidget);
    expect(find.text('  我的回复  '), findsOneWidget);
    fail = false;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(sent, '我的回复');
    expect(find.byType(TextField), findsNothing);
  });
  testWidgets('pending submission prevents duplicate send and dismissal', (
    tester,
  ) async {
    final pending = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCommentReplyComposer(
                context,
                targetName: '用户',
                send: (_) {
                  calls++;
                  return pending.future;
                },
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '回复');
    await tester.tap(find.text('发送'));
    await tester.pump();
    await tester.tap(find.text('发送中…'));
    await tester.pump();
    expect(calls, 1);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });
}
