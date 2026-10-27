import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';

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
                        subtitle: '降低各首歌曲音量差异，自动控制音量',
                        value: player.volumeNormalizationEnabled,
                        onChanged: player.setVolumeNormalizationEnabled,
                      ),
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.auto_awesome_rounded,
                        iconColor: colorScheme.primary,
                        title: '智能音质',
                        subtitle: '播放失败时自动降级音质重试',
                        value: player.smartQualityEnabled,
                        onChanged: player.setSmartQualityEnabled,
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
                  const SettingsSectionHeader(title: '页面与歌词'),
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
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.blur_on_rounded,
                        iconColor: colorScheme.primary,
                        title: '歌词非高亮行高斯模糊',
                        subtitle: '全屏歌词非当前行呈现景深模糊效果（默认关闭，若卡顿建议关闭）',
                        value: player.lyricBlurEnabled,
                        onChanged: player.setLyricBlurEnabled,
                      ),
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.play_circle_outline_rounded,
                        iconColor: colorScheme.primary,
                        title: '歌词页播放控制',
                        subtitle: '在歌词页显示进度条和播放按钮，关闭后专注看歌词',
                        value: player.lyricPlaybackControlsEnabled,
                        onChanged: player.setLyricPlaybackControlsEnabled,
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
