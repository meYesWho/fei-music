import 'dart:ui';
import 'package:flutter/material.dart';
import '../../services/app_haptics.dart';
import '../../models/app_version.dart';
import '../design_tokens.dart';
import '../widgets/app_settings_button.dart';
import 'package:flutter/services.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/download_controller.dart';
import '../../controllers/player_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../controllers/local_music_controller.dart';
import '../../services/cache_service.dart';
import '../../services/music_api.dart';
import '../../services/ios_live_activity_service.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/music_navigation_sidebar.dart';
import '../widgets/liquid_navigation_track.dart';
import '../widgets/lazy_indexed_stack.dart';
import '../widgets/artwork.dart';
import '../widgets/car_left_player_panel.dart';
import '../adaptive_layout.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'player_page.dart';
import 'search_page.dart';
import 'settings_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.api,
    required this.auth,
    required this.player,
    required this.cache,
    required this.downloads,
    required this.theme,
    required this.localMusic,
    this.updateCheck,
  });

  final MusicApi api;
  final AuthController auth;
  final PlayerController player;
  final CacheService cache;
  final DownloadController downloads;
  final ThemeController theme;
  final LocalMusicController localMusic;
  final Future<AppVersionInfo?>? updateCheck;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  var _index = 1; // Default to '推荐' tab (index 1) in landscape
  var _lastHomeTab =
      1; // 首页分区：1 推荐、2 电台、3 排行榜、4 听书。
  /// 底部 tab（1 推荐、2 电台、3 排行榜、4 听书）映射到首页分区
  /// （0 推荐、1 排行榜、2 电台、3 听书）。
  int get _homeSectionIndex {
    final tab = _index == 0 ? _lastHomeTab : _index;
    return switch (tab) { 3 => 1, 2 => 2, 4 => 3, _ => 0 };
  }
  final _navigatorKey = GlobalKey<NavigatorState>();

  // 播放页覆盖层
  bool _playerVisible = false;
  int _playerInitialPage = 0;
  int _playerOpenRequestId = 0;
  late final AnimationController _playerController;
  double _playerDragStartValue = 1.0; // 手势开始时动画值
  double _playerDragDistance = 0; // 跟随手指的累计拖动距离
  double _playerScreenWidth = 1;
  double? _carPanelWidthDraft;
  double _carPanelDragStartX = 0;
  double _carPanelDragStartWidth = 0;
  bool _carPanelSideAtDragStart = false;
  double _carPanelDragEndX = 0;
  bool _showCarPanelActions = false;
  late final _CarPanelRouteObserver _carPanelRouteObserver;

  @override
  void initState() {
    super.initState();
    _carPanelRouteObserver = _CarPanelRouteObserver((showActions) {
      if (mounted && _showCarPanelActions != showActions) {
        setState(() => _showCarPanelActions = showActions);
      }
    });
    _playerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    IosLiveActivityService.openLyricsRequests.addListener(
      _openPlayerFromLiveActivity,
    );
    widget.player.addListener(_handlePendingLiveActivityLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (IosLiveActivityService.hasPendingOpenLyricsRequest) {
        _openPlayerFromLiveActivity();
      }
    });
  }

  @override
  void dispose() {
    IosLiveActivityService.openLyricsRequests.removeListener(
      _openPlayerFromLiveActivity,
    );
    widget.player.removeListener(_handlePendingLiveActivityLink);
    _playerController.dispose();
    super.dispose();
  }

  void _openPlayerFromLiveActivity() {
    if (!mounted || widget.player.currentSong == null) return;
    IosLiveActivityService.consumeOpenLyricsRequest();
    setState(() {
      _playerInitialPage = 1;
      _playerOpenRequestId += 1;
      _playerVisible = true;
    });
    _playerController.forward(from: 0);
  }

  void _handlePendingLiveActivityLink() {
    if (IosLiveActivityService.hasPendingOpenLyricsRequest &&
        widget.player.currentSong != null) {
      _openPlayerFromLiveActivity();
    }
  }

  void _openPlayer() {
    setState(() {
      _playerInitialPage = 0;
      _playerOpenRequestId += 1;
      _playerVisible = true;
    });
    _playerController.forward(from: 0);
  }

  void _closePlayer() {
    _playerController.reverse().then((_) {
      if (mounted) {
        setState(() => _playerVisible = false);
      }
    });
  }

  Widget _wrapPlayerOverlay(Widget shell) {
    return Stack(
      children: [
        TickerMode(enabled: !_playerVisible, child: shell),
        if (_playerVisible) Positioned.fill(child: _buildPlayerOverlay()),
      ],
    );
  }

  Widget _buildPlayerOverlay() {
    // 手表等极小屏上左缘手势条按比例收窄，否则 60dp 会吞掉近 1/3 屏宽的
    // 触摸事件，导致播放页中部竖滑失效（内容看着"滑不动"）。
    final isWatch = AdaptiveLayout.isWatch(context);
    // 左缘手势条起点：TopBar（SafeArea + 8 padding + 48 按钮）之下，
    // 避免 opaque 条遮挡播放页左上角返回按钮。
    final topBarBottom =
        MediaQuery.paddingOf(context).top + (isWatch ? 40 : 64);
    // 底部留出控制按钮与歌词缩放按钮区域，避免 opaque 条遮挡点击。
    final bottomControlsHeight =
        MediaQuery.paddingOf(context).bottom + (isWatch ? 48 : 96);
    return Stack(
      children: [
        SlideTransition(
          position: _playerController.drive(
            Tween<Offset>(
              begin: const Offset(1.0, 0.0),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          // ClipRect 必须放在 SlideTransition 内部、包着 PlayerPage：
          // 1) 播放页内的 _ArtworkBackground 使用 OverflowBox 把封面放大
          //    1.5 倍 + ImageFiltered(blur 34)，模糊层是 offscreen layer
          //    合成，会绕过外层 Stack 的 clip；ClipRect 作为 ImageFiltered
          //    的 RenderObject 祖先能约束其绘制边界；
          // 2) ClipRect 跟随 SlideTransition 移动，裁剪边界 = 移动后的
          //    播放页边界，关闭时放大溢出的模糊封面被裁掉，不再盖在底层
          //    首页上造成"模糊遮罩"。
          child: RepaintBoundary(
            child: ClipRect(
              child: PlayerPage(
                key: ValueKey(_playerOpenRequestId),
                player: widget.player,
                auth: widget.auth,
                onClose: _closePlayer,
                initialPage: _playerInitialPage,
              ),
            ),
          ),
        ),
        // 左缘手势条：opaque 独占左缘触摸（Stack 命中测试自上而下，命中后
        // 不再交给下层 PageView），保证"从屏幕左边向右滑动关闭"一定生效。
        Positioned(
          left: 0,
          top: topBarBottom,
          bottom: bottomControlsHeight,
          width: isWatch ? 24 : 60,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (details) {
              _playerDragStartValue = _playerController.value;
              _playerScreenWidth = MediaQuery.sizeOf(context).width;
              _playerDragDistance = 0;
            },
            onHorizontalDragUpdate: (details) {
              final delta = details.primaryDelta ?? 0;
              _playerDragDistance += delta;
              final maxDrag = _playerScreenWidth;
              final progress =
                  (_playerDragStartValue - (_playerDragDistance / maxDrag))
                      .clamp(0.0, 1.0);
              _playerController.value = progress;
            },
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              final shouldClose =
                  _playerDragDistance > _playerScreenWidth * 0.25 ||
                  (velocity > 200 && _playerDragDistance > 0);
              _playerDragDistance = 0;
              if (shouldClose) {
                _closePlayer();
              } else {
                _playerController.animateBack(1.0);
              }
            },
          ),
        ),
      ],
    );
  }

  int _getPortraitIndex() {
    return _index == 0 ? 1 : 0;
  }

  void _setPortraitIndex(int index) {
    setState(() {
      _index = index == 0 ? _lastHomeTab : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppShortcutScope(player: widget.player, child: _buildShell(context));
  }

  Widget _buildShell(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;

    // 车机布局：横屏时显示可配置位置和宽度的歌词播放面板。
    // 关闭时回到普通布局（宽屏用 NavigationRail），与原项目行为一致；
    // 平板横屏适配留给上游后续开发。
    if (isLandscape && widget.theme.carModeEnabled) {
      final panelOnRight = _carPanelWidthDraft == null
          ? widget.theme.carPanelOnRight
          : _carPanelSideAtDragStart;
      final panelWidth =
          _carPanelWidthDraft ?? widget.theme.carPanelWidthFor(size.width);
      // 车机模式下文字相对放大（保留系统无障碍设置）。
      final baseTextScaler = MediaQuery.textScalerOf(context);
      final scaledTextScaler = _RelativeTextScaler(
        base: baseTextScaler,
        multiplier: ThemeController.carModeFontScaleFactor,
      );
      return _wrapPlayerOverlay(
        MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaledTextScaler),
          child: PopScope(
            // 拦截 Android 返回键：先尝试 pop 内层 Navigator（搜索/设置/歌单等
            // push 到内层 Navigator 的页面），内层无法 pop 时才退出应用。
            // 不加 PopScope 会导致返回键只 pop root Navigator（只有一个 AppShell
            // route），从歌单页面返回直接退出应用。
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (_playerVisible) {
                _closePlayer();
                return;
              }
              final nav = _navigatorKey.currentState;
              if (nav != null && nav.canPop()) {
                nav.pop();
              } else {
                SystemNavigator.pop();
              }
            },
            child: Scaffold(
              body: Row(
                // Change paint order without recreating the browsing Navigator.
                textDirection: panelOnRight
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                children: [
                  // ExcludeSemantics 规避 CarLeftPlayerPanel 频繁响应 player 更新
                  // 导致的 Windows AXTree 竞态崩溃（Flutter Windows 引擎 bug）
                  ExcludeSemantics(
                    child: CarLeftPlayerPanel(
                      width: panelWidth,
                      player: widget.player,
                      auth: widget.auth,
                      showActions: _showCarPanelActions,
                      onOpenPlayer: _openPlayer,
                    ),
                  ),
                  SizedBox(
                    width: 12,
                    child: GestureDetector(
                      key: const ValueKey('car-panel-resize-handle'),
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (details) {
                        _carPanelDragStartX = details.globalPosition.dx;
                        _carPanelDragEndX = details.globalPosition.dx;
                        _carPanelDragStartWidth = panelWidth;
                        _carPanelSideAtDragStart = panelOnRight;
                        setState(() => _carPanelWidthDraft = panelWidth);
                      },
                      onHorizontalDragUpdate: (details) {
                        _carPanelDragEndX = details.globalPosition.dx;
                        final delta = details.globalPosition.dx -
                            _carPanelDragStartX;
                        final signedDelta = _carPanelSideAtDragStart
                            ? -delta
                            : delta;
                        final minimumWidth =
                            size.width >= 600 ? 300.0 : size.width / 2;
                        setState(() {
                          _carPanelWidthDraft = (_carPanelDragStartWidth +
                                  signedDelta)
                              .clamp(minimumWidth, size.width * .66)
                              .toDouble();
                        });
                      },
                      onHorizontalDragEnd: (_) async {
                        final crossedCenter = _carPanelSideAtDragStart
                            ? _carPanelDragEndX < size.width * .4
                            : _carPanelDragEndX > size.width * .6;
                        final widthFraction =
                            (_carPanelWidthDraft ?? panelWidth) / size.width;
                        setState(() => _carPanelWidthDraft = null);
                        if (crossedCenter) {
                          AppHaptics.selectionClick();
                          await widget.theme.setCarPanelOnRight(
                            !_carPanelSideAtDragStart,
                          );
                        }
                        await widget.theme.setCarPanelWidthFraction(
                          widthFraction,
                        );
                      },
                      child: Tooltip(
                        message: '拖动调整面板宽度，拖过中线切换左右位置',
                        child: Center(
                          child: Container(
                            width: 2,
                            height: 22,
                            decoration: BoxDecoration(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: .32,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Navigator(
                      key: _navigatorKey,
                      observers: [_carPanelRouteObserver],
                      onGenerateRoute: (settings) {
                        return MaterialPageRoute(
                          builder: (navContext) {
                            final homePage = HomePage(
                              updateCheck: widget.updateCheck,
                              api: widget.api,
                              auth: widget.auth,
                              player: widget.player,
                              cache: widget.cache,
                              theme: widget.theme,
                              downloads: widget.downloads,
                              localMusic: widget.localMusic,
                              sectionIndex: _homeSectionIndex,
                              onTabSwitch: (index) {
                                setState(() {
                                  _index = index;
                                  if (index >= 1 && index <= 4) {
                                    _lastHomeTab = index;
                                  }
                                });
                              },
                            );

                            final libraryPage = LibraryPage(
                              api: widget.api,
                              auth: widget.auth,
                              player: widget.player,
                              downloads: widget.downloads,
                              theme: widget.theme,
                              localMusic: widget.localMusic,
                            );

                            final pages = [homePage, libraryPage];
                            final activePageIndex = _index == 0 ? 1 : 0;

                            return Scaffold(
                              body: Column(
                                children: [
                                  _buildCarTopNavBar(navContext, colorScheme),
                                  const Divider(height: 1),
                                  Expanded(
                                    child: LazyIndexedStack(
                                      index: activePageIndex,
                                      children: pages,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Original Portrait Layout
    final useNavRail = size.width >= 720;
    final portraitIndex = _getPortraitIndex();

    final homePage = HomePage(
      updateCheck: widget.updateCheck,
      api: widget.api,
      auth: widget.auth,
      player: widget.player,
      cache: widget.cache,
      theme: widget.theme,
      downloads: widget.downloads,
      localMusic: widget.localMusic,
      sectionIndex: _homeSectionIndex,
      onTabSwitch: (index) {
        setState(() {
          _index = index;
          if (index >= 1 && index <= 4) {
            _lastHomeTab = index;
          }
        });
      },
    );

    final libraryPage = LibraryPage(
      api: widget.api,
      auth: widget.auth,
      player: widget.player,
      downloads: widget.downloads,
      theme: widget.theme,
      localMusic: widget.localMusic,
    );

    final pages = [homePage, libraryPage];

    Widget mainContent = LazyIndexedStack(
      index: portraitIndex,
      children: pages,
    );

    if (!useNavRail) {
      var swipeDistance = 0.0;
      mainContent = GestureDetector(
        onHorizontalDragStart: (_) => swipeDistance = 0,
        onHorizontalDragUpdate: (details) => swipeDistance += details.delta.dx,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() < 250 && swipeDistance.abs() < 60) return;
          final left = velocity.abs() >= 250 ? velocity < 0 : swipeDistance < 0;
          _setPortraitIndex(left ? 1 : 0);
        },
        child: mainContent,
      );
    }

    if (useNavRail) {
      mainContent = Row(
        children: [
          MusicNavigationSidebar(
            currentIndex: portraitIndex,
            onSelected: _setPortraitIndex,
            player: widget.player,
            onOpenPlayer: _openPlayer,
          ),
          Expanded(child: mainContent),
        ],
      );
    }

    return _wrapPlayerOverlay(
      PopScope(
        canPop: !_playerVisible,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_playerVisible) {
            _closePlayer();
          }
        },
        child: Scaffold(
          extendBody: true,
          backgroundColor: Colors.transparent,
          body: LiquidGlassBackground(
            child: AdaptiveContentPadding(child: mainContent),
          ),
          bottomNavigationBar: useNavRail
              ? null
              : _LiquidGlassBottomBar(
                  currentIndex: portraitIndex,
                  onTap: _setPortraitIndex,
                  player: widget.player,
                  onOpenPlayer: _openPlayer,
                ),
        ),
      ),
    );
  }

  Widget _buildCarTopNavBar(BuildContext context, ColorScheme colorScheme) {
    const tabs = [(0, '我的'), (1, '推荐'), (3, '排行榜'), (2, '电台'), (4, '听书')];
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      // 顶部加上状态栏高度，避免导航栏内容被状态栏遮挡
      padding: EdgeInsets.fromLTRB(16, topInset, 16, 0),
      height: 72 + topInset,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compactSearch = constraints.maxWidth < 520;
          final iconOnlySearch = constraints.maxWidth < 340;
          return Row(
            children: [
              // Keep the search target prominent without crowding short nav bars.
              Tooltip(
                message: '搜索',
                child: Material(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: .72,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.xxl),
                    side: BorderSide(
                      color: colorScheme.primary.withValues(alpha: .16),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const ValueKey('car-search'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SearchPage(
                          api: widget.api,
                          auth: widget.auth,
                          player: widget.player,
                        ),
                      ),
                    ),
                    child: SizedBox(
                      height: 56,
                      width: iconOnlySearch ? 64 : (compactSearch ? 128 : 156),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: iconOnlySearch ? 8 : 16,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: colorScheme.onSurface,
                              size: 30,
                            ),
                            if (!iconOnlySearch) ...[
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  '搜索',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colorScheme.onSurface,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: compactSearch ? 12 : 24),
              // Compact text tabs keep the home navigation from competing
              // with the player and browsing content.
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in tabs)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: _CarNavigationTab(
                            label: entry.$2,
                            selected: _index == entry.$1,
                            onTap: () {
                              AppHaptics.selectionClick();
                              setState(() {
                                _index = entry.$1;
                                if (entry.$1 >= 1 && entry.$1 <= 4) {
                                  _lastHomeTab = entry.$1;
                                }
                              });
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // Settings Icon
              AppSettingsButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SettingsPage(
                        api: widget.api,
                        auth: widget.auth,
                        player: widget.player,
                        theme: widget.theme,
                        downloads: widget.downloads,
                        cache: widget.cache,
                        localMusic: widget.localMusic,
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CarNavigationTab extends StatelessWidget {
  const _CarNavigationTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? colors.primaryContainer : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CarPanelRouteObserver extends NavigatorObserver {
  _CarPanelRouteObserver(this.onActionsVisibilityChanged);

  final ValueChanged<bool> onActionsVisibilityChanged;
  final List<Route<dynamic>> _routes = [];

  void _notifyVisibility() {
    onActionsVisibilityChanged(_routes.length > 1);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _notifyVisibility();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _notifyVisibility();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _notifyVisibility();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) {
      _routes[index] = newRoute;
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
    _notifyVisibility();
  }
}

/// 在已有 [TextScaler] 基础上再乘固定倍数（Flutter 内置 TextScaler 无 `*` 运算符）。
class _RelativeTextScaler extends TextScaler {
  const _RelativeTextScaler({required this.base, required this.multiplier});

  final TextScaler base;
  final double multiplier;

  @override
  double scale(double fontSize) => base.scale(fontSize) * multiplier;

  @override
  double get textScaleFactor {
    // ignore: deprecated_member_use
    final baseFactor = base.textScaleFactor;
    return baseFactor * multiplier;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _RelativeTextScaler &&
          base == other.base &&
          multiplier == other.multiplier;

  @override
  int get hashCode => Object.hash(base, multiplier);

  @override
  String toString() => '$base × $multiplier';
}

/// 全局快捷键作用域（桌面端）：空格播放/暂停，左右键切歌。
class AppShortcutScope extends StatelessWidget {
  const AppShortcutScope({
    super.key,
    required this.player,
    required this.child,
  });

  final PlayerController player;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: {
        const SingleActivator(LogicalKeyboardKey.space):
            const _PlayPauseIntent(),
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            const _NextIntent(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            const _PreviousIntent(),
      },
      child: Actions(
        actions: {
          _PlayPauseIntent: CallbackAction<_PlayPauseIntent>(
            onInvoke: (_) {
              // 输入框聚焦时不拦截空格。
              final focused = FocusManager.instance.primaryFocus;
              final editing = focused?.context
                  ?.findAncestorWidgetOfExactType<EditableText>();
              if (editing == null) player.togglePlay();
              return null;
            },
          ),
          _NextIntent: CallbackAction<_NextIntent>(
            onInvoke: (_) {
              player.next();
              return null;
            },
          ),
          _PreviousIntent: CallbackAction<_PreviousIntent>(
            onInvoke: (_) {
              player.previous();
              return null;
            },
          ),
        },
        child: Focus(autofocus: true, child: child),
      ),
    );
  }
}

class _PlayPauseIntent extends Intent {
  const _PlayPauseIntent();
}

class _NextIntent extends Intent {
  const _NextIntent();
}

class _PreviousIntent extends Intent {
  const _PreviousIntent();
}

/// 悬浮胶囊形态的液态玻璃底栏（集成居中圆形音乐封面与环形进度条）。
class _LiquidGlassBottomBar extends StatelessWidget {
  const _LiquidGlassBottomBar({
    required this.currentIndex,
    required this.onTap,
    required this.player,
    required this.onOpenPlayer,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final PlayerController player;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return RepaintBoundary(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            28,
            0,
            28,
            bottomInset > 0 ? bottomInset : 14,
          ),
          child: Container(
            height: 60,
            constraints: const BoxConstraints(maxWidth: 360),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: .28)
                      : scheme.shadow.withValues(alpha: .07),
                  blurRadius: 24,
                  spreadRadius: -6,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: .12)
                      : scheme.shadow.withValues(alpha: .025),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
                if (!isDark)
                  BoxShadow(
                    color: Colors.white.withValues(alpha: .45),
                    blurRadius: 10,
                    spreadRadius: 1,
                    offset: const Offset(0, -1),
                  ),
              ],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: scheme.outlineVariant.withValues(
                  alpha: isDark ? .16 : .20,
                ),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(100),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: const [0, .28, .68, 1],
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: .10),
                              scheme.surface.withValues(alpha: .58),
                              scheme.surface.withValues(alpha: .48),
                              Colors.white.withValues(alpha: .07),
                            ]
                          : [
                              Colors.white.withValues(alpha: .80),
                              scheme.surface.withValues(alpha: .64),
                              scheme.surface.withValues(alpha: .56),
                              Colors.white.withValues(alpha: .72),
                            ],
                    ),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: .14)
                          : Colors.white.withValues(alpha: .85),
                      width: 1,
                    ),
                  ),
                  child: LiquidNavigationTrack(
                    selectedIndex: currentIndex,
                    onChanged: onTap,
                    subtle: true,
                    child: Row(
                      children: [
                        _LiquidNavItem(
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home_rounded,
                          label: '首页',
                          isSelected: currentIndex == 0,
                          onTap: () => onTap(0),
                        ),
                        _CenterPlayerDisc(
                          player: player,
                          onOpenPlayer: onOpenPlayer,
                        ),
                        _LiquidNavItem(
                          icon: Icons.person_outline_rounded,
                          activeIcon: Icons.person_rounded,
                          label: '我的',
                          isSelected: currentIndex == 1,
                          onTap: () => onTap(1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底栏中央圆形黑胶唱片封面与环形进度条控制器。
class _CenterPlayerDisc extends StatefulWidget {
  const _CenterPlayerDisc({required this.player, required this.onOpenPlayer});

  final PlayerController player;
  final VoidCallback onOpenPlayer;

  @override
  State<_CenterPlayerDisc> createState() => _CenterPlayerDiscState();
}

class _CenterPlayerDiscState extends State<_CenterPlayerDisc>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _rotationController;
  bool _appInBackground = false;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
    WidgetsBinding.instance.addObserver(this);
    _syncRotation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInBackground = state != AppLifecycleState.resumed;
    _syncRotation();
  }

  @override
  void didUpdateWidget(covariant _CenterPlayerDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRotation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rotationController.dispose();
    super.dispose();
  }

  void _syncRotation() {
    if (widget.player.isPlaying && !_appInBackground) {
      if (!_rotationController.isAnimating) {
        _rotationController.repeat();
      }
    } else if (_rotationController.isAnimating) {
      _rotationController.stop(canceled: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: widget.player,
      builder: (context, _) {
        _syncRotation();
        final song = widget.player.currentSong;
        final hasSong = song != null;

        return RepaintBoundary(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: hasSong
                ? () {
                    AppHaptics.lightImpact();
                    widget.onOpenPlayer();
                  }
                : null,
            onLongPress: hasSong
                ? () {
                    AppHaptics.lightImpact();
                    widget.player.togglePlay();
                  }
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox.square(
                dimension: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // 1. 外圈环形播放进度条（仅显示已播放进度弧线）
                    // 高频 position 独立订阅，避免整条底栏随进度重建；
                    // 联合 player：暂停期间新歌 duration 解析完成也能刷新。
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        widget.player,
                        widget.player.positionNotifier,
                      ]),
                      builder: (context, _) {
                        final position = widget.player.positionNotifier.value;
                        final durationMs =
                            widget.player.duration.inMilliseconds;
                        final positionMs = position.inMilliseconds;
                        final progress =
                            (durationMs > 0 ? (positionMs / durationMs) : 0.0)
                                .clamp(0.0, 1.0);
                        return SizedBox.square(
                          dimension: 46,
                          child: CircularProgressIndicator(
                            value: hasSong ? progress : 0.0,
                            strokeWidth: 2.2,
                            strokeCap: StrokeCap.round,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              colorScheme.primary,
                            ),
                            backgroundColor: Colors.transparent,
                          ),
                        );
                      },
                    ),
                    // 2. 内部黑胶唱片/专辑封面
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .20),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: hasSong
                            ? RepaintBoundary(
                                child: RotationTransition(
                                  turns: _rotationController,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Artwork(
                                        url: song.coverUrl,
                                        size: 38,
                                        borderRadius: 38,
                                      ),
                                      // 唱片同心圆边缘纹理
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: .25,
                                            ),
                                            width: 0.8,
                                          ),
                                        ),
                                        child: const SizedBox.expand(),
                                      ),
                                      // 中心轴孔微光
                                      Center(
                                        child: Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0F131A),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.black.withValues(
                                                alpha: .35,
                                              ),
                                              width: 0.8,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : Container(
                                color: colorScheme.primaryContainer,
                                child: Icon(
                                  Icons.music_note_rounded,
                                  size: 20,
                                  color: colorScheme.primary,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LiquidNavItem extends StatelessWidget {
  const _LiquidNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedColor = colorScheme.primary;
    final unselectedColor = colorScheme.onSurfaceVariant.withValues(alpha: .85);

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            AppHaptics.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(100),
          splashColor: selectedColor.withValues(alpha: .12),
          highlightColor: selectedColor.withValues(alpha: .06),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      isSelected ? activeIcon : icon,
                      key: ValueKey<bool>(isSelected),
                      color: isSelected ? selectedColor : unselectedColor,
                      size: isSelected ? 23 : 22,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: isSelected ? selectedColor : unselectedColor,
                      height: 1.1,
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
