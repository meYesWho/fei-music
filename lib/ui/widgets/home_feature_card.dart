import 'package:flutter/material.dart';

import 'retryable_network_image.dart';

/// 首页电台与 MV 使用相同的封面、标题和说明排版。
class HomeFeatureCard extends StatelessWidget {
  const HomeFeatureCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.imageUrl,
    this.loading = false,
    this.actionIcon = Icons.play_arrow_rounded,
    this.artworkIcon = Icons.music_note_rounded,
  });

  final String title;
  final String subtitle;
  final String? imageUrl;
  final VoidCallback onTap;
  final bool loading;
  final IconData actionIcon;
  final IconData artworkIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(12));
    return Semantics(
      button: true,
      enabled: !loading,
      label: '$title，$subtitle',
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [scheme.primaryContainer, scheme.secondaryContainer],
                ),
              ),
              child: Center(
                child: Icon(
                  artworkIcon,
                  size: 36,
                  color: scheme.onPrimaryContainer.withValues(alpha: .35),
                ),
              ),
            ),
            if (imageUrl?.isNotEmpty == true)
              RetryableNetworkImage(url: imageUrl!, cacheWidth: 320),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [.3, 1],
                  colors: [Colors.transparent, Color(0xCC161020)],
                ),
              ),
            ),
            Positioned(
              right: 7,
              top: 7,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .25),
                  shape: BoxShape.circle,
                ),
                child: loading
                    ? const Padding(
                        padding: EdgeInsets.all(6),
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: Colors.white,
                        ),
                      )
                    : Icon(actionIcon, size: 17, color: Colors.white),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xD9FFFFFF),
                        fontSize: 11,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: radius,
                  onTap: loading ? null : onTap,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
