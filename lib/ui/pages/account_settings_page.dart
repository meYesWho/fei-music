import 'package:flutter/material.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/player_controller.dart';
import '../../services/music_api.dart';
import '../adaptive_layout.dart';
import '../design_tokens.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/status_bar_overlay.dart';
import 'playback_history_page.dart';
import 'playback_stats_page.dart';
import 'vip_info_page.dart';

class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({
    super.key,
    required this.api,
    required this.auth,
    required this.player,
  });

  final MusicApi api;
  final AuthController auth;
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
            title: const Text('我的信息'),
          ),
          body: SafeArea(
            top: false,
            child: AnimatedBuilder(
              animation: Listenable.merge([auth, auth.vipClaim, player]),
              builder: (context, _) {
                return AdaptiveContentPadding(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      SettingsCard(
                        children: [
                          SettingsTile(
                            icon: Icons.sync_rounded,
                            iconColor: colorScheme.primary,
                            title: '同步个人信息',
                            subtitle: '刷新头像、昵称和歌单数据',
                            loading: auth.isLoading,
                            onTap: auth.isLoading
                                ? null
                                : () => auth.refreshProfile(),
                          ),
                          SettingsDivider(),
                          SettingsTile(
                            icon: Icons.workspace_premium_rounded,
                            iconColor: const Color(0xFFE8A33D),
                            title: '我的 VIP',
                            subtitle: auth.vipInfo?.hasActiveVip == true
                                ? '${auth.vipInfo!.displayLabel}${auth.vipInfo!.primaryEndTime != null ? ' · ${auth.vipInfo!.primaryEndTime} 到期' : ''}'
                                : 'VIP 状态与每日福利',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    VipInfoPage(api: api, auth: auth),
                              ),
                            ),
                          ),
                          SettingsDivider(),
                          SettingsSwitchTile(
                            icon: Icons.card_giftcard_rounded,
                            iconColor: const Color(0xFFE8A33D),
                            title: '自动签到领取 VIP',
                            subtitle:
                                auth.vipClaim.lastMessage ??
                                '每日打开应用自动签到并升级概念版 VIP',
                            value: auth.vipClaim.autoEnabled,
                            onChanged: (enabled) => auth.vipClaim
                                .setAutoEnabled(enabled, session: auth.session),
                          ),
                          SettingsDivider(),
                          SettingsSwitchTile(
                            icon: Icons.bar_chart_rounded,
                            iconColor: colorScheme.primary,
                            title: '增加听歌时长',
                            subtitle: '每播放 30 分钟自动同步一次',
                            value: player.addListeningTimeEnabled,
                            onChanged: player.setAddListeningTimeEnabled,
                          ),
                          SettingsDivider(),
                          SettingsTile(
                            icon: Icons.bar_chart_rounded,
                            iconColor: colorScheme.primary,
                            title: '播放统计',
                            subtitle: '听歌时长、最常听歌手等',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    PlaybackStatsPage(player: player),
                              ),
                            ),
                          ),
                          SettingsDivider(),
                          SettingsTile(
                            icon: Icons.history_rounded,
                            iconColor: colorScheme.primary,
                            title: '播放历史',
                            subtitle: '最近播放的歌曲',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PlaybackHistoryPage(
                                  api: api,
                                  auth: auth,
                                  player: player,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: auth.isLoading
                                  ? null
                                  : () => _confirmLogout(context),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colorScheme.error,
                                backgroundColor: colorScheme.error.withValues(
                                  alpha:
                                      colorScheme.brightness == Brightness.dark
                                      ? .10
                                      : .04,
                                ),
                                disabledBackgroundColor: colorScheme.onSurface
                                    .withValues(alpha: .04),
                                minimumSize: const Size(0, 56),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xl,
                                  vertical: AppSpacing.lg,
                                ),
                                side: BorderSide(
                                  color: auth.isLoading
                                      ? colorScheme.onSurface.withValues(
                                          alpha: .08,
                                        )
                                      : colorScheme.error.withValues(
                                          alpha: .16,
                                        ),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.lg,
                                  ),
                                ),
                                textStyle: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1,
                                    ),
                              ),
                              child: const Text('退出登录'),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('退出登录'),
          content: const Text('确定要退出当前账号吗？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('退出登录'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;
    await auth.logout();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}
