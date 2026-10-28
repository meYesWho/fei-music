import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/release_notes.dart';
import '../widgets/liquid_glass_ui.dart';
import '../design_tokens.dart';

import '../../config/app_config.dart';
import '../../services/music_api.dart';
import '../../services/app_update_service.dart';
import '../widgets/app_update_widgets.dart';
import '../adaptive_layout.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.api});

  final MusicApi api;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AdaptiveContentPadding(
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                title: const Text('关于'),
                surfaceTintColor: Colors.transparent,
                scrolledUnderElevation: 0,
                backgroundColor: colorScheme.surface,
              ),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    _AppLogo(),
                    const SizedBox(height: 16),
                    Text(
                      AppConfig.appName,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '版本 ${AppConfig.appVersion}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '一个专注播放体验的音乐应用。',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '本项目仅供学习交流使用，请勿用于商业用途。',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                  child: _InfoSection(
                    children: [
                      const _InfoRow(label: '应用名称', value: AppConfig.appName),
                      const _InfoRow(
                        label: '版本号',
                        value: AppConfig.appVersion,
                      ),
                      const _InfoRow(label: '作者', value: '小飞、神仙小慧、越吃越多'),
                      const _InfoRow(label: '联系我们', value: '微信 asd626062'),
                    ],
                  ),
                ),
              ),
              if (AppConfig.updatesEnabled &&
                  AppUpdateService.isSupportedPlatform)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
                    child: OutlinedButton.icon(
                      onPressed: () => checkAppUpdateManually(context: context),
                      icon: const Icon(Icons.system_update_alt_rounded),
                      label: const Text('检查更新'),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
                  child: const _ReleaseNotesSection(),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseNotesSection extends StatefulWidget {
  const _ReleaseNotesSection();

  @override
  State<_ReleaseNotesSection> createState() => _ReleaseNotesSectionState();
}

class _ReleaseNotesSectionState extends State<_ReleaseNotesSection> {
  late Future<List<ReleaseNotes>> _notes = _load();

  Future<List<ReleaseNotes>> _load() async =>
      ReleaseNotes.parse(await rootBundle.loadString('update.md'));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '更新日志',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        FutureBuilder<List<ReleaseNotes>>(
          future: _notes,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: () => setState(() => _notes = _load()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('日志加载失败，点击重试'),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final notes = snapshot.data!;
            final current = notes.where(
              (note) => note.matchesVersion(AppConfig.appVersion),
            );
            final history = notes.where(
              (note) => !note.matchesVersion(AppConfig.appVersion),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final note in current)
                  _ReleaseNoteCard(release: note, isCurrent: true),
                if (history.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    '历史版本',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final note in history) ...[
                    _ReleaseNoteCard(release: note, isCurrent: false),
                    const SizedBox(height: 12),
                  ],
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ReleaseNoteCard extends StatelessWidget {
  const _ReleaseNoteCard({required this.release, required this.isCurrent});

  final ReleaseNotes release;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text(
          'v${release.displayVersion}',
          style:
              (isCurrent
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.titleMedium)
                  ?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (isCurrent)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Text(
                '当前版本',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
    return LiquidGlassCard(
      borderRadius: AppRadius.xl,
      padding: isCurrent ? const EdgeInsets.all(20) : EdgeInsets.zero,
      enableTouchFlex: false,
      backgroundColor: isCurrent
          ? colors.primaryContainer.withValues(alpha: .45)
          : colors.surfaceContainerLow.withValues(alpha: .85),
      borderColor: isCurrent
          ? colors.primary.withValues(alpha: .2)
          : colors.outlineVariant.withValues(alpha: .3),
      child: isCurrent
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                if (release.date.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    release.date,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _ReleaseNoteBody(release: release),
              ],
            )
          : Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  key: PageStorageKey('release-${release.version}'),
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  title: title,
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      [
                        if (release.date.isNotEmpty) release.date,
                        '${release.groups.fold<int>(0, (count, group) => count + group.items.length)} 项更新',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  children: [_ReleaseNoteBody(release: release)],
                ),
              ),
            ),
    );
  }
}

class _ReleaseNoteBody extends StatelessWidget {
  const _ReleaseNoteBody({required this.release});
  final ReleaseNotes release;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in release.groups.indexed) ...[
          if (entry.$1 > 0) const SizedBox(height: 20),
          Text(
            entry.$2.title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          for (final item in entry.$2.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox.square(dimension: 4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurface,
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// 应用 Logo，使用 lib/assets/logo.png。
class _AppLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 108,
      height: 108,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: .22),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        child: Image.asset(
          'lib/assets/logo.png',
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              color: colorScheme.primaryContainer,
              child: Icon(
                Icons.music_note_rounded,
                size: 56,
                color: colorScheme.primary,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InfoSection extends StatelessWidget {
  const _InfoSection({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: AppRadius.lg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      enableTouchFlex: false,
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
