import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import '../../models/player_visual_style.dart';

import '../adaptive_layout.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/status_bar_overlay.dart';

class PlaybackSettingsPage extends StatelessWidget {
  const PlaybackSettingsPage({super.key, required this.player});

  final PlayerController player;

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
            title: const Text('播放页'),
          ),
          body: AnimatedBuilder(
            animation: player,
            builder: (context, _) => AdaptiveContentPadding(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  const SettingsSectionHeader(title: '播放行为'),
                  const SizedBox(height: 8),
                  SettingsCard(
                    children: [
                      SettingsSwitchTile(
                        icon: Icons.volume_up_rounded,
                        iconColor: colorScheme.primary,
                        title: '音量均衡',
                        subtitle: player.isVolumeNormalizationSupported
                            ? '降低各首歌曲音量差异，自动控制音量'
                            : '当前设备暂不支持，为避免杂音已停用',
                        value: player.volumeNormalizationEnabled,
                        onChanged: player.isVolumeNormalizationSupported
                            ? player.setVolumeNormalizationEnabled
                            : null,
                      ),
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.power_settings_new_rounded,
                        iconColor: colorScheme.primary,
                        title: '开机自启播放',
                        subtitle: '打开应用时自动加载并播放推荐歌单',
                        value: player.autoPlayOnStartupEnabled,
                        onChanged: player.setAutoPlayOnStartupEnabled,
                      ),
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.history_rounded,
                        iconColor: colorScheme.primary,
                        title: '恢复上次播放列表',
                        subtitle: '打开应用时自动加载并播放上一次播放的列表（与开机自启播放互斥）',
                        value: player.resumeLastPlaylistOnStartupEnabled,
                        onChanged: player.setResumeLastPlaylistOnStartupEnabled,
                      ),
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.bluetooth_audio_rounded,
                        iconColor: colorScheme.primary,
                        title: '连接新音频设备自动播放',
                        subtitle: '连接蓝牙或耳机时自动恢复播放',
                        value: player.autoPlayOnDeviceConnected,
                        onChanged: player.setAutoPlayOnDeviceConnected,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SettingsSectionHeader(title: '播放页视觉'),
                  const SizedBox(height: 8),
                  SettingsCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '封面样式',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '默认使用慧声飞扬当前样式，可随时切换。',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: PlayerCoverStyle.values.map((style) {
                                final selected =
                                    player.playerCoverStyle == style;
                                return ChoiceChip(
                                  avatar: Icon(switch (style) {
                                    PlayerCoverStyle.classic =>
                                      Icons.album_outlined,
                                    PlayerCoverStyle.vinyl =>
                                      Icons.album_rounded,
                                    PlayerCoverStyle.prism =>
                                      Icons.crop_square_rounded,
                                    PlayerCoverStyle.immersive =>
                                      Icons.gradient_rounded,
                                  }, size: 18),
                                  label: Text(style.label),
                                  selected: selected,
                                  onSelected: (_) =>
                                      player.setPlayerCoverStyle(style),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              PlayerCoverStyle.values
                                  .firstWhere(
                                    (style) => style == player.playerCoverStyle,
                                  )
                                  .description,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SettingsDivider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '播放页背景动效',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: PlayerBackgroundStyle.values.map((
                                style,
                              ) {
                                return ChoiceChip(
                                  avatar: Icon(switch (style) {
                                    PlayerBackgroundStyle.coverBlur =>
                                      Icons.blur_on_rounded,
                                    PlayerBackgroundStyle.fluidAurora =>
                                      Icons.waves_rounded,
                                    PlayerBackgroundStyle.rhythmHalo =>
                                      Icons.motion_photos_on_rounded,
                                    PlayerBackgroundStyle.starlightNebula =>
                                      Icons.auto_awesome_rounded,
                                  }, size: 18),
                                  label: Text(style.label),
                                  selected:
                                      player.playerBackgroundStyle == style,
                                  onSelected:
                                      player.playerCoverStyle ==
                                          PlayerCoverStyle.immersive
                                      ? null
                                      : (_) => player.setPlayerBackgroundStyle(
                                          style,
                                        ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              player.playerCoverStyle ==
                                      PlayerCoverStyle.immersive
                                  ? '沉浸渐变封面使用自身的融色背景。'
                                  : PlayerBackgroundStyle.values
                                        .firstWhere(
                                          (style) =>
                                              style ==
                                              player.playerBackgroundStyle,
                                        )
                                        .description,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SettingsSectionHeader(title: '页面'),
                  const SizedBox(height: 8),
                  SettingsCard(
                    children: [
                      SettingsSwitchTile(
                        icon: Icons.stay_current_portrait_rounded,
                        iconColor: colorScheme.primary,
                        title: '播放页面保持屏幕常亮',
                        subtitle: '开启后全屏播放页保持常亮，关闭后跟随系统自动休眠',
                        value: player.keepScreenOnEnabled,
                        onChanged: player.setKeepScreenOnEnabled,
                      ),
                    ],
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
