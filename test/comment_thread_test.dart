import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/services/comment_models.dart';
import 'package:kgka_music_hl/services/comment_thread.dart';

void main() {
  test(
    'groups children after parent and rejoins orphan when another page arrives',
    () {
      const child = CommentItem(id: 'c', parentId: 'p', content: '子回复');
      const parent = CommentItem(id: 'p', parentId: '0', content: '父回复');
      final orphan = buildCommentThread([child]);
      expect(orphan.single.orphan, true);
      final joined = buildCommentThread([child, parent, parent]);
      expect(joined.map((e) => e.comment.id), ['p', 'c']);
      expect(joined.map((e) => e.depth), [0, 1]);
      expect(joined.last.orphan, false);
    },
  );
  test('cycles and missing ids do not lose valid replies or hang', () {
    final tree = buildCommentThread(const [
      CommentItem(id: 'a', parentId: 'b', content: 'A'),
      CommentItem(id: 'b', parentId: 'a', content: 'B'),
      CommentItem(id: 's', parentId: 's', content: 'self'),
    ]);
    expect(tree.map((e) => e.comment.id).toSet(), {'a', 'b', 's'});
    expect(tree, hasLength(3));
  });
}
