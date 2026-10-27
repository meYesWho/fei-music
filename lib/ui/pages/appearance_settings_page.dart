import 'package:flutter/material.dart';

import '../../controllers/theme_controller.dart';
import 'personalization_settings_page.dart';
import 'playback_panel_settings_page.dart';

import '../adaptive_layout.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/status_bar_overlay.dart';

class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key, required this.theme});

  final ThemeController theme;

  String _fontScaleLabel(double scale) {
    if (scale >= 1.2) return '特大';
    if (scale >= 1.1) return '大';
    return '标准';
  }

  Future<void> _selectFontScale(
    BuildContext context,
    ThemeController theme,
  ) async {
    final selected = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '字体大小',
                  style: Theme.of(
                    sheetContext,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                for (final scale in ThemeController.fontScaleOptions) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      scale == theme.fontScale
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: scale == theme.fontScale
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                    title: Text(_fontScaleLabel(scale)),
                    subtitle: Text(
                      scale == 1.0
                          ? '默认大小'
                          : scale == 1.1
                          ? '整体放大 10%'
                          : '整体放大 20%',
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(scale),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (selected != null) {
      await theme.setFontScale(selected);
    }
  }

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
            title: const Text('个性化'),
          ),
          body: AnimatedBuilder(
            animation: theme,
            builder: (context, _) => AdaptiveContentPadding(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  const SettingsSectionHeader(title: '外观'),
                  const SizedBox(height: 8),
                  SettingsCard(
                    children: [
                      SettingsTile(
                        icon: Icons.palette_rounded,
                        iconColor: colorScheme.primary,
                        title: '皮肤与背景',
                        subtitle: '配色方案与自定义全局背景图',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PersonalizationSettingsPage(
                              themeController: theme,
                            ),
                          ),
                        ),
                      ),
                      const SettingsDivider(),
                      SettingsTile(
                        icon: Icons.text_fields_rounded,
                        iconColor: colorScheme.primary,
                        title: '字体大小',
                        subtitle: _fontScaleLabel(theme.fontScale),
                        onTap: () => _selectFontScale(context, theme),
                      ),
                      const SettingsDivider(),
                      SettingsSwitchTile(
                        icon: Icons.blur_linear_rounded,
                        iconColor: colorScheme.primary,
                        title: '液态玻璃动效',
                        subtitle: '全屏流体极光与悬浮磨砂质感（若翻动歌词或界面掉帧建议关闭）',
                        value: theme.liquidGlassEnabled,
                        onChanged: (value) =>
                            theme.setLiquidGlassEnabled(value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
