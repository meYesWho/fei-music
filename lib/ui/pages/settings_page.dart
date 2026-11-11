import '../../services/cover_service.dart';
import 'package:flutter/material.dart';
import '../widgets/liquid_glass_ui.dart';
import '../design_tokens.dart';
import '../widgets/status_bar_overlay.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/download_controller.dart';
import '../../controllers/player_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../controllers/local_music_controller.dart';
import '../../services/cache_service.dart';
import '../../services/music_api.dart';
import '../widgets/audio_effects_sheet.dart';
import '../widgets/audio_quality_sheet.dart';
import '../widgets/toast.dart';
import 'about_page.dart';
import 'audio_interruption_settings_page.dart';
import 'download_location_page.dart';
import 'lyrics_settings_page.dart';
import 'legal_information_page.dart';
import 'playback_settings_page.dart';
import 'playback_panel_settings_page.dart';
import 'account_settings_page.dart';
import 'personalization_settings_page.dart';
import '../widgets/settings_widgets.dart';
import '../adaptive_layout.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.api,
    required this.auth,
    required this.player,
    required this.theme,
    this.localMusic,
    this.cache,
    this.downloads,
  });

  final MusicApi api;
  final AuthController auth;
  final PlayerController player;
  final ThemeController theme;
  final LocalMusicController? localMusic;
  final CacheService? cache;
  final DownloadController? downloads;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return StatusBarOverlay(
      brightness: colorScheme.brightness,
      child: LiquidGlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            title: const Text('设置'),
          ),
          body: AnimatedBuilder(
            animation: Listenable.merge([auth, player, ?localMusic, theme]),
            builder: (context, _) {
              return AdaptiveContentPadding(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    // Account section
                    SettingsSectionHeader(title: '账号'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsTile(
                          icon: Icons.manage_accounts_rounded,
                          iconColor: colorScheme.primary,
                          title: '我的信息',
                          subtitle: '同步个人信息、自动签到与听歌时长',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AccountSettingsPage(
                                api: api,
                                auth: auth,
                                player: player,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const SettingsSectionHeader(title: '常用'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final label = Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.high_quality_rounded,
                                    color: colorScheme.primary,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '默认音质',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              );
                              final options = AudioQualityOptions(
                                compact: true,
                                selected: player.audioQuality,
                                onChanged: (quality) {
                                  player.setAudioQuality(quality);
                                },
                              );
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  label,
                                  const SizedBox(height: 12),
                                  options,
                                ],
                              );
                            },
                          ),
                        ),
                        const SettingsDivider(),
                        SettingsTile(
                          icon: Icons.graphic_eq_rounded,
                          iconColor: colorScheme.primary,
                          title: '音效',
                          subtitle: player.audioEffectsLabel,
                          onTap: () => showAudioEffectsSheet(
                            context: context,
                            player: player,
                          ),
                        ),
                        const SettingsDivider(),
                        SettingsTile(
                          icon: Icons.lyrics_rounded,
                          iconColor: colorScheme.primary,
                          title: '歌词',
                          subtitle: '歌词样式、显示效果、蓝牙歌词与桌面歌词',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LyricsSettingsPage(
                                player: player,
                                theme: theme,
                              ),
                            ),
                          ),
                        ),
                        const SettingsDivider(),
                        SettingsTile(
                          icon: Icons.palette_rounded,
                          iconColor: colorScheme.primary,
                          title: '个性化',
                          subtitle: '外观模式、配色、背景与界面缩放',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PersonalizationSettingsPage(
                                themeController: theme,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const SettingsSectionHeader(title: '布局'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsSwitchTile(
                          icon: Icons.screen_rotation_rounded,
                          iconColor: colorScheme.primary,
                          title: '横屏模式',
                          subtitle: '允许手机横屏时自动旋转（平板默认开启）',
                          value: theme.landscapeEnabled,
                          onChanged: (value) {
                            theme.setLandscapeEnabled(
                              value,
                              AdaptiveLayout.isTablet(context),
                            );
                          },
                        ),
                        const SettingsDivider(),
                        SettingsSwitchTile(
                          icon: Icons.directions_car_rounded,
                          iconColor: colorScheme.primary,
                          title: '车机模式',
                          subtitle: '横屏时显示歌词播放面板并放大文字',
                          value: theme.carModeEnabled,
                          onChanged: (value) => theme.setCarModeEnabled(value),
                        ),
                        const SettingsDivider(),
                        SettingsTile(
                          icon: Icons.view_sidebar_rounded,
                          iconColor: colorScheme.primary,
                          title: '播放面板',
                          subtitle:
                              '${theme.carPanelOnRight ? '右侧' : '左侧'}显示 · 宽度 ${(theme.carPanelWidthFraction * 100).round()}%',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  PlaybackPanelSettingsPage(theme: theme),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Playback section
                    SettingsSectionHeader(title: '播放'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsTile(
                          icon: Icons.play_circle_outline_rounded,
                          iconColor: colorScheme.primary,
                          title: '播放页',
                          subtitle: '音量均衡、自动播放与屏幕常亮',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  PlaybackSettingsPage(player: player),
                            ),
                          ),
                        ),
                        SettingsDivider(),
                        SettingsTile(
                          icon: Icons.block_rounded,
                          title: '后台打断机制',
                          subtitle: _audioInterruptionSummary(player),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  AudioInterruptionSettingsPage(player: player),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Cache section
                    SettingsSectionHeader(title: '缓存'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsTile(
                          icon: Icons.storage_rounded,
                          iconColor: colorScheme.primary,
                          title: '缓存管理',
                          subtitle: '查看和清理缓存',
                          onTap: () => _showCacheManagement(context),
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        SettingsTile(
                          icon: Icons.folder_rounded,
                          iconColor: colorScheme.primary,
                          title: '下载位置',
                          subtitle: '公共 Music 目录或自定义文件夹',
                          onTap: downloads == null
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DownloadLocationPage(
                                      downloads: downloads!,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // About and legal information
                    SettingsSectionHeader(title: '关于我们'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsTile(
                          icon: Icons.info_outline_rounded,
                          iconColor: colorScheme.primary,
                          title: '关于我们',
                          subtitle: '版本、作者与更新日志',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AboutPage(api: api),
                            ),
                          ),
                        ),
                        const SettingsDivider(),
                        SettingsTile(
                          icon: Icons.description_outlined,
                          iconColor: colorScheme.primary,
                          title: '用户协议',
                          subtitle: '使用范围、内容权利与数据说明',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const UserAgreementPage(),
                            ),
                          ),
                        ),
                        const SettingsDivider(),
                        SettingsTile(
                          icon: Icons.gavel_rounded,
                          iconColor: colorScheme.primary,
                          title: '免责声明',
                          subtitle: '第三方服务、版权与使用责任',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const DisclaimerPage(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  String _audioInterruptionSummary(PlayerController player) {
    final parts = <String>[];
    if (!player.audioInterruptionEnabled) parts.add('已阻止打断');
    if (player.autoResumeAfterInterruption) parts.add('自动恢复');
    return parts.isEmpty ? '未开启' : parts.join(' · ');
  }

  /// 打开缓存管理 BottomSheet。
  Future<void> _showCacheManagement(BuildContext context) async {
    final cache = this.cache;
    final downloads = this.downloads;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) {
        return _CacheManagementSheet(cache: cache, downloads: downloads);
      },
    );
  }
}

/// 缓存管理 BottomSheet。
class _CacheManagementSheet extends StatefulWidget {
  const _CacheManagementSheet({this.cache, this.downloads});

  final CacheService? cache;
  final DownloadController? downloads;

  @override
  State<_CacheManagementSheet> createState() => _CacheManagementSheetState();
}

class _CacheManagementSheetState extends State<_CacheManagementSheet> {
  int? _dataCacheSize;
  int? _downloadSize;
  int? _playCacheSize;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _loadSizes();
  }

  Future<void> _loadSizes() async {
    int? dataCache, download, playCache;
    if (widget.cache != null) {
      try {
        dataCache = await widget.cache!.getCacheSize();
      } catch (_) {}
    }
    if (widget.downloads != null) {
      try {
        download = await widget.downloads!.getDownloadDirSize();
      } catch (_) {}
      try {
        playCache = await widget.downloads!.getPlayCacheDirSize();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _dataCacheSize = dataCache;
        _downloadSize = download;
        _playCacheSize = playCache;
      });
    }
  }

  String _formatSize(int? bytes) {
    if (bytes == null) return '计算中…';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatLimit(int? bytes) {
    if (bytes == null) return '300 MB';
    if (bytes < 0) return '无限制';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).round()} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).round()} GB';
  }

  Future<void> _selectCacheLimit(BuildContext context) async {
    final downloads = widget.downloads;
    if (downloads == null) return;

    final currentLimit = downloads.playCacheLimit;
    final options = [
      (label: '100 MB', value: 100 * 1024 * 1024),
      (label: '300 MB', value: 300 * 1024 * 1024),
      (label: '500 MB', value: 500 * 1024 * 1024),
      (label: '1 GB', value: 1024 * 1024 * 1024),
      (label: '2 GB', value: 2 * 1024 * 1024 * 1024),
      (label: '5 GB', value: 5 * 1024 * 1024 * 1024),
      (label: '无限制', value: -1),
    ];

    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('设置播放缓存上限'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: options.map((opt) {
                return RadioListTile<int>(
                  title: Text(opt.label),
                  value: opt.value,
                  groupValue: currentLimit,
                  onChanged: (val) {
                    Navigator.of(dialogContext).pop(val);
                  },
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _clearing = true);
      try {
        await downloads.setPlayCacheLimit(selected);
        await _loadSizes();
        Toast.success('已修改缓存上限');
      } catch (_) {
        Toast.error('修改失败');
      }
      if (mounted) {
        setState(() => _clearing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '缓存管理',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 16),
            _CacheItem(
              icon: Icons.storage_rounded,
              title: '数据缓存',
              size: _formatSize(_dataCacheSize),
              onClear:
                  widget.cache != null &&
                      _dataCacheSize != null &&
                      _dataCacheSize! > 0
                  ? () async {
                      setState(() => _clearing = true);
                      try {
                        await widget.cache!.clearAllCache();
                        CoverService.instance.clearCache();
                        await _loadSizes();
                        if (mounted) {
                          Toast.success('数据缓存已清理');
                        }
                      } catch (_) {
                        if (mounted) {
                          Toast.error('清理失败');
                        }
                      }
                      if (mounted) {
                        setState(() => _clearing = false);
                      }
                    }
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              '数据缓存最多 20 MB / 400 条，自动清理超过 30 天的数据。下载文件不受影响。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            _CacheItem(
              icon: Icons.download_rounded,
              title: '下载文件',
              size: _formatSize(_downloadSize),
              onClear: null, // 下载文件用户主动管理，不提供一键清理
            ),
            const SizedBox(height: 10),
            _CacheItem(
              icon: Icons.cached_rounded,
              title: '播放缓存',
              size: _formatSize(_playCacheSize),
              onClear:
                  widget.downloads != null &&
                      _playCacheSize != null &&
                      _playCacheSize! > 0
                  ? () async {
                      setState(() => _clearing = true);
                      try {
                        await widget.downloads!.clearPlayCache();
                        await _loadSizes();
                        if (mounted) {
                          Toast.success('播放缓存已清理');
                        }
                      } catch (_) {
                        if (mounted) {
                          Toast.error('清理失败');
                        }
                      }
                      if (mounted) {
                        setState(() => _clearing = false);
                      }
                    }
                  : null,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.rule_rounded,
                    size: 22,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '播放缓存上限',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          _formatLimit(widget.downloads?.playCacheLimit),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _selectCacheLimit(context),
                    child: const Text('修改'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (_clearing) const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }
}

/// 缓存管理中的单项条目。
class _CacheItem extends StatelessWidget {
  const _CacheItem({
    required this.icon,
    required this.title,
    required this.size,
    this.onClear,
  });

  final IconData icon;
  final String title;
  final String size;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  size,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onClear != null)
            TextButton(
              onPressed: onClear,
              child: Text('清理', style: TextStyle(color: colorScheme.error)),
            ),
        ],
      ),
    );
  }
}
