import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import '../../core/lyric_switch_animation.dart';
import '../widgets/toast.dart';
import 'desktop_lyrics_settings_page.dart';

import '../adaptive_layout.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/status_bar_overlay.dart';

class LyricsSettingsPage extends StatelessWidget {
  const LyricsSettingsPage({super.key, required this.player});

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
            title: const Text('歌词'),
          ),
          body: AnimatedBuilder(
            animation: player,
            builder: (context, _) => AdaptiveContentPadding(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  const SettingsSectionHeader(title: '显示与效果'),
                  const SizedBox(height: 8),
                  SettingsCard(
                    children: [
                      SettingsSwitchTile(
                        icon: Icons.blur_on_rounded,
                        iconColor: colorScheme.primary,
                        title: '歌词非高亮行高斯模糊',
                        subtitle: '全屏歌词非当前行呈现景深模糊效果（默认关闭，若卡顿建议关闭）',
                        value: player.lyricBlurEnabled,
                        onChanged: player.setLyricBlurEnabled,
                      ),
                      const SettingsDivider(),
                      SettingsTile(
                        icon: Icons.auto_awesome_rounded,
                        iconColor: colorScheme.primary,
                        title: '歌词切换动画',
                        subtitle: player.lyricSwitchAnimationPreset.label,
                        onTap: () =>
                            _selectLyricSwitchAnimation(context, player),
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
                  if (player.isBluetoothLyricsSupported) ...[
                    const SizedBox(height: 24),
                    const SettingsSectionHeader(title: '蓝牙歌词'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsSwitchTile(
                          icon: Icons.directions_car_rounded,
                          iconColor: colorScheme.primary,
                          title: '车载蓝牙歌词',
                          subtitle: '将实时歌词推送到车机或第三方车载歌词 App 显示',
                          value: player.bluetoothLyricsEnabled,
                          onChanged: player.setBluetoothLyricsEnabled,
                        ),
                      ],
                    ),
                  ],
                  if (player.isDesktopLyricsSupported) ...[
                    const SizedBox(height: 24),
                    const SettingsSectionHeader(title: '桌面歌词'),
                    const SizedBox(height: 8),
                    SettingsCard(
                      children: [
                        SettingsSwitchTile(
                          icon: Icons.lyrics_rounded,
                          iconColor: colorScheme.primary,
                          title: '桌面歌词',
                          subtitle: '在其他应用上方显示歌词悬浮窗',
                          value: player.desktopLyricsEnabled,
                          onChanged: (value) async {
                            await player.setDesktopLyricsEnabled(value);
                            if (!player.desktopLyricsEnabled && value) {
                              Toast.error('需要悬浮窗权限才能使用桌面歌词');
                            }
                          },
                        ),
                        if (player.desktopLyricsEnabled) ...[
                          SettingsDivider(),
                          SettingsTile(
                            icon: Icons.tune_rounded,
                            iconColor: colorScheme.primary,
                            title: '桌面歌词设置',
                            subtitle: '透明度、颜色、锁定位置等',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    DesktopLyricsSettingsPage(player: player),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _selectLyricSwitchAnimation(
  BuildContext context,
  PlayerController player,
) async {
  final selected = await showModalBottomSheet<LyricSwitchAnimationPreset>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: RadioGroup<LyricSwitchAnimationPreset>(
        groupValue: player.lyricSwitchAnimationPreset,
        onChanged: (value) {
          if (value != null) Navigator.of(sheetContext).pop(value);
        },
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: LyricSwitchAnimationPreset.values.map((preset) {
              return RadioListTile<LyricSwitchAnimationPreset>(
                value: preset,
                title: Text(preset.label),
                subtitle: Text(preset.description),
              );
            }).toList(),
          ),
        ),
      ),
    ),
  );
  if (selected != null) {
    await player.setLyricSwitchAnimationPreset(selected);
  }
}
