import 'package:flutter/material.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../services/audiobook_service.dart';
import '../widgets/artwork.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/mini_player.dart';

class AudiobookScaffold extends StatelessWidget {
  const AudiobookScaffold({
    super.key,
    required this.title,
    required this.player,
    required this.auth,
    required this.child,
  });
  final String title;
  final PlayerController player;
  final AuthController auth;
  final Widget child;
  @override
  Widget build(BuildContext context) => LiquidGlassBackground(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: child,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: MiniPlayer(player: player, auth: auth),
            ),
          ),
        ],
      ),
    ),
  );
}

class AudiobookTile extends StatelessWidget {
  const AudiobookTile({
    super.key,
    required this.book,
    required this.onTap,
    this.compact = false,
  });
  final Audiobook book;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = book.title;
    final author = book.author?.isNotEmpty == true ? book.author! : '有声书';
    final intro = book.intro;

    if (compact) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Artwork(
                url: book.coverUrl,
                size: 112,
                icon: Icons.menu_book_rounded,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: .38),
            width: 1,
          ),
        ),
        child: Material(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Artwork(
                      url: book.coverUrl,
                      size: 72,
                      icon: Icons.menu_book_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.28,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (book.chapterCount != null) ...[
                              const SizedBox(width: 8),
                              _ChapterBadge(count: book.chapterCount!),
                            ],
                          ],
                        ),
                        if (intro?.isNotEmpty == true) ...[
                          const SizedBox(height: 5),
                          Text(
                            intro!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: .8,
                              ),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 集数标签：主色淡底 + 主色文字，比正文更轻但比灰字更醒神。
class _ChapterBadge extends StatelessWidget {
  const _ChapterBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$count 集',
        style: TextStyle(
          fontSize: 11,
          height: 1.3,
          fontWeight: FontWeight.w500,
          color: scheme.primary,
        ),
      ),
    );
  }
}

class AudiobookLoadState extends StatelessWidget {
  const AudiobookLoadState({
    super.key,
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.empty,
    required this.onLoad,
    this.emptyMessage = '暂时没有内容',
  });
  final bool loading, hasMore, empty;
  final String? error;
  final VoidCallback onLoad;
  final String emptyMessage;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Center(
      child: loading
          ? const CircularProgressIndicator()
          : error != null
          ? Column(
              children: [
                Text(error!, textAlign: TextAlign.center),
                TextButton(onPressed: onLoad, child: const Text('重试')),
              ],
            )
          : empty
          ? Column(
              children: [
                Text(emptyMessage, textAlign: TextAlign.center),
                if (hasMore)
                  TextButton(onPressed: onLoad, child: const Text('继续加载')),
              ],
            )
          : hasMore
          ? TextButton(onPressed: onLoad, child: const Text('加载更多'))
          : const Text('已加载全部内容'),
    ),
  );
}
