import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/release_notes.dart';
import '../widgets/liquid_glass_ui.dart';
import '../design_tokens.dart';

import '../../config/app_config.dart';
import '../../controllers/auth_controller.dart';
import '../../services/music_api.dart';
import '../../services/app_update_service.dart';
import '../../services/app_haptics.dart';
import '../widgets/app_update_widgets.dart';
import '../widgets/toast.dart';
import '../adaptive_layout.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key, required this.api, this.auth});

  final MusicApi api;

  /// 用于判断当前用户是否属于内部账号（昵称含「越吃」时默认放开服务器地址）。
  final AuthController? auth;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  /// 连续点击应用名称解锁服务器地址设置所需的次数。
  static const _unlockTapCount = 3;

  /// 相邻两次点击超过该间隔则重新计数。
  static const _unlockTapWindow = Duration(milliseconds: 1500);

  bool _serverUnlocked = false;
  int _nameTapCount = 0;
  DateTime? _lastNameTapAt;

  /// 昵称包含该关键字的内部账号，进入本页即默认展示服务器地址设置。
  static const _unlockNicknameKeyword = '越吃';

  @override
  void initState() {
    super.initState();
    _serverUnlocked = _nicknameUnlocksServer(widget.auth?.profile?.nickname);
    widget.auth?.addListener(_syncUnlockFromProfile);
  }

  @override
  void didUpdateWidget(covariant AboutPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auth != widget.auth) {
      oldWidget.auth?.removeListener(_syncUnlockFromProfile);
      widget.auth?.addListener(_syncUnlockFromProfile);
    }
    _syncUnlockFromProfile();
  }

  @override
  void dispose() {
    widget.auth?.removeListener(_syncUnlockFromProfile);
    super.dispose();
  }

  bool _nicknameUnlocksServer(String? nickname) =>
      nickname?.contains(_unlockNicknameKeyword) == true;

  /// 登录资料异步到位后自动解锁；已解锁不再回退，避免中途闪烁。
  void _syncUnlockFromProfile() {
    if (_serverUnlocked || !mounted) return;
    if (!_nicknameUnlocksServer(widget.auth?.profile?.nickname)) return;
    setState(() => _serverUnlocked = true);
  }

  /// 连击计数：解锁隐藏的服务器地址设置项。
  void _handleAppNameTap() {
    if (_serverUnlocked) return;
    final now = DateTime.now();
    final last = _lastNameTapAt;
    if (last == null || now.difference(last) > _unlockTapWindow) {
      _nameTapCount = 0;
    }
    _lastNameTapAt = now;
    _nameTapCount++;
    if (_nameTapCount < _unlockTapCount) return;
    _nameTapCount = 0;
    setState(() => _serverUnlocked = true);
    AppHaptics.selectionClick();
    Toast.show('已解锁服务器地址');
  }

  /// 弹出服务器地址编辑框；返回空串表示恢复默认，null 表示取消。
  Future<void> _editServerAddress() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) =>
          _ServerAddressDialog(initialValue: AppConfig.effectiveBaseUrl),
    );
    if (result == null) return;
    if (result.isEmpty) {
      await AppConfig.saveCustomBaseUrl(null);
      if (!mounted) return;
      setState(() {});
      Toast.show('已恢复默认服务器地址');
      return;
    }
    await AppConfig.saveCustomBaseUrl(result);
    if (!mounted) return;
    setState(() {});
    Toast.show('服务器地址已保存，重启应用后生效');
  }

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
                    // 隐藏入口：连续点击应用名称 3 次可解锁服务器地址设置。
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _handleAppNameTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        child: Text(
                          AppConfig.appName,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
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
                      const _InfoRow(label: '版本号', value: AppConfig.appVersion),
                      const _InfoRow(label: '作者', value: '小飞、神仙小慧、越吃越多'),
                      if (_serverUnlocked)
                        _ServerAddressRow(
                          value: AppConfig.effectiveBaseUrl,
                          isCustom: AppConfig.hasCustomBaseUrl,
                          onTap: _editServerAddress,
                        ),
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

/// 校验服务器地址：必须是 http/https 且可被 Uri 解析。
bool _isValidServerUrl(String value) {
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    return false;
  }
  final uri = Uri.tryParse(value);
  return uri != null && uri.host.isNotEmpty;
}

/// 服务器地址编辑框。
///
/// 返回值通过 `Navigator.pop` 传出：地址字符串表示保存，空串表示恢复默认，
/// null 表示取消。
class _ServerAddressDialog extends StatefulWidget {
  const _ServerAddressDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends State<_ServerAddressDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final input = _controller.text.trim();
    if (!_isValidServerUrl(input)) {
      Toast.show('请输入以 http:// 或 https:// 开头的有效地址', type: ToastType.error);
      return;
    }
    Navigator.of(context).pop(input);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      title: const Text('服务器地址'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            style: theme.textTheme.bodyMedium,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'API 地址',
              hintText: 'https://example.com',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '需以 http:// 或 https:// 开头，修改后重启应用生效。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(''),
          child: const Text('恢复默认'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

/// 解锁后追加的「服务器地址」行，版式沿用 [_InfoRow]，仅多一个状态徽标。
class _ServerAddressRow extends StatelessWidget {
  const _ServerAddressRow({
    required this.value,
    required this.isCustom,
    required this.onTap,
  });

  final String value;
  final bool isCustom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Text(
              '服务器地址',
              style: theme.textTheme.bodyMedium?.copyWith(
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
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ServerTag(label: isCustom ? '自定义' : '默认'),
          ],
        ),
      ),
    );
  }
}

/// 服务器地址状态徽标（主题色浅底）。
class _ServerTag extends StatelessWidget {
  const _ServerTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
