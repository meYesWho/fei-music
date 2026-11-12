import 'comment_models.dart';

class CommentThreadEntry {
  const CommentThreadEntry(this.comment, this.depth, this.orphan);
  final CommentItem comment;
  final int depth;
  final bool orphan;
}

/// Preserve server order between siblings; a newly loaded parent adopts orphans.
List<CommentThreadEntry> buildCommentThread(List<CommentItem> replies) {
  final byId = <String, CommentItem>{};
  for (final reply in replies) {
    byId.putIfAbsent(reply.id, () => reply);
  }
  final children = <String, List<CommentItem>>{};
  final roots = <CommentItem>[];
  bool orphan(CommentItem item) =>
      item.parentId != null &&
      item.parentId!.isNotEmpty &&
      item.parentId != '0' &&
      item.parentId != item.id &&
      !byId.containsKey(item.parentId);
  for (final item in byId.values) {
    final parent = item.parentId;
    if (parent == null ||
        parent == '0' ||
        parent == item.id ||
        !byId.containsKey(parent)) {
      roots.add(item);
    } else {
      children.putIfAbsent(parent, () => []).add(item);
    }
  }
  final result = <CommentThreadEntry>[];
  final visited = <String>{};
  void append(CommentItem root) {
    final stack = <(CommentItem, int)>[(root, 0)];
    while (stack.isNotEmpty) {
      final (item, depth) = stack.removeLast();
      if (!visited.add(item.id)) continue;
      result.add(CommentThreadEntry(item, depth, orphan(item)));
      for (final child in (children[item.id] ?? <CommentItem>[]).reversed) {
        stack.add((child, depth + 1));
      }
    }
  }

  for (final root in roots) {
    append(root);
  }
  // Malformed cycles must not hide comments or loop forever.
  for (final item in byId.values) {
    append(item);
  }
  return result;
}
