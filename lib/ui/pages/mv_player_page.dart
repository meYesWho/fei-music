import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../controllers/theme_controller.dart';
import '../../services/mv_service.dart';
import '../app_theme.dart';

class MvPlayerPage extends StatefulWidget {
  const MvPlayerPage({
    super.key,
    required this.video,
    required this.uri,
    this.resolveUri,
  });

  final MusicVideo video;
  final Uri uri;
  final Future<Uri> Function()? resolveUri;

  @override
  State<MvPlayerPage> createState() => _MvPlayerPageState();
}

class _MvPlayerPageState extends State<MvPlayerPage>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  String? _error;
  bool _initializing = false;
  bool _wasPlaying = false;
  int _initializationSerial = 0;
  bool _fullscreen = false;
  bool _controlsVisible = true;
  Timer? _controlsTimer;
  bool _foreground = true;
  bool _autoplay = true;
  double? _drag;
  List<DeviceOrientation>? _restoreOrientations;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    unawaited(_initialize());
  }

  Future<void> _initialize({bool refreshUri = false}) async {
    if (_initializing) return;
    _initializing = true;
    final serial = ++_initializationSerial;
    _controlsTimer?.cancel();
    final old = _controller;
    _controller = null;
    old?.removeListener(_refresh);
    if (old != null) unawaited(old.dispose());
    _error = null;
    _drag = null;
    _wasPlaying = false;
    _controlsVisible = true;
    _autoplay = _foreground;
    if (mounted) setState(() {});
    try {
      final uri = refreshUri && widget.resolveUri != null
          ? await widget.resolveUri!().timeout(const Duration(seconds: 30))
          : widget.uri;
      if (!mounted || serial != _initializationSerial) return;
      final controller = VideoPlayerController.networkUrl(
        uri,
        // Own lifecycle handling prevents the plugin from auto-resuming on return.
        videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
      );
      _controller = controller;
      controller.addListener(_refresh);
      await controller.initialize().timeout(const Duration(seconds: 30));
      if (!mounted || _controller != controller) return;
      if (_foreground && _autoplay) await controller.play();
    } catch (_) {
      if (!mounted || serial != _initializationSerial) return;
      _controlsTimer?.cancel();
      setState(() {
        _error = 'MV 播放失败，请检查网络后重试';
        _controlsVisible = true;
      });
    } finally {
      if (serial == _initializationSerial) _initializing = false;
    }
  }

  void _refresh() {
    if (!mounted) return;
    final value = _controller?.value;
    final playing = value?.isPlaying == true;
    final stopped =
        !playing || value?.hasError == true || value?.isCompleted == true;
    setState(() {
      if (stopped) _controlsVisible = true;
    });
    if (stopped) {
      _controlsTimer?.cancel();
    } else if (!_wasPlaying) {
      _scheduleControlsHide();
    }
    _wasPlaying = playing;
  }

  Future<void> _control(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      _controlsTimer?.cancel();
      if (mounted) {
        setState(() {
          _error = 'MV 播放失败，请检查网络后重试';
          _controlsVisible = true;
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _autoplay = false;
      _controlsTimer?.cancel();
      if (mounted) setState(() => _controlsVisible = true);
      final controller = _controller;
      if (controller != null) unawaited(_control(controller.pause));
    }
  }

  bool get _mobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    if (!_fullscreen ||
        _controller?.value.isPlaying != true ||
        _controller?.value.hasError == true ||
        _controller?.value.isCompleted == true ||
        !_foreground ||
        _drag != null ||
        MediaQuery.of(context).accessibleNavigation) {
      return;
    }
    _controlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleControlsHide();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _toggleFullscreen() {
    if (_fullscreen) {
      _restoreDirection();
    } else if (_mobile) {
      final view = View.of(context);
      final tablet =
          view.display.size.shortestSide / view.display.devicePixelRatio >= 600;
      final theme = ThemeController.instance;
      _restoreOrientations =
          tablet || theme.landscapeEnabled || theme.carModeEnabled
          ? DeviceOrientation.values
          : const [DeviceOrientation.portraitUp];
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
    }
    setState(() {
      _fullscreen = !_fullscreen;
      _controlsVisible = true;
    });
    if (_fullscreen) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
      );
      _scheduleControlsHide();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _restoreDirection() {
    if (_fullscreen) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    final orientations = _restoreOrientations;
    _restoreOrientations = null;
    if (orientations != null) {
      unawaited(SystemChrome.setPreferredOrientations(orientations));
    }
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _initializationSerial++;
    WidgetsBinding.instance.removeObserver(this);
    _restoreDirection();
    final controller = _controller;
    controller?.removeListener(_refresh);
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  String _time(Duration value) {
    final seconds = value.inSeconds;
    final minutes = seconds ~/ 60;
    return '$minutes:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  Widget _controls(VideoPlayerController controller) {
    final value = controller.value;
    final duration = value.duration.inMilliseconds;
    final progress =
        _drag ??
        (duration <= 0
            ? 0.0
            : (value.position.inMilliseconds / duration).clamp(0.0, 1.0));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Slider(
          value: progress,
          semanticFormatterCallback: (fraction) =>
              _time(Duration(milliseconds: (duration * fraction).round())),
          onChangeStart: (_) {
            _controlsTimer?.cancel();
            setState(() => _drag = progress);
          },
          onChanged: duration <= 0
              ? null
              : (fraction) => setState(() => _drag = fraction),
          onChangeEnd: (fraction) async {
            await _control(
              () => controller.seekTo(
                Duration(milliseconds: (duration * fraction).round()),
              ),
            );
            if (mounted) {
              setState(() => _drag = null);
              _scheduleControlsHide();
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              IconButton(
                tooltip: value.isPlaying
                    ? '暂停'
                    : value.isCompleted
                    ? '重新播放'
                    : '播放',
                icon: Icon(
                  value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
                onPressed: () => _control(() async {
                  if (value.isPlaying) {
                    await controller.pause();
                  } else if (_foreground) {
                    if (value.isCompleted) {
                      await controller.seekTo(Duration.zero);
                    }
                    await controller.play();
                  }
                  if (mounted) _scheduleControlsHide();
                }),
              ),
              Expanded(
                child: Text(
                  '${_time(Duration(milliseconds: (duration * progress).round()))} / ${_time(value.duration)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: _fullscreen ? '退出全屏' : '全屏',
                icon: Icon(
                  _fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
                onPressed: _toggleFullscreen,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final value = controller?.value;
    final error =
        _error ?? (value?.hasError == true ? 'MV 播放失败，请检查网络后重试' : null);
    // 沿用应用自身的暗色主题（与全局配色一致），而不是 Material 默认配色，
    // 避免播放页颜色与应用主题脱节。视频区域仍以纯黑衬底保证观感。
    final theme = AppTheme.dark(seedColor: ThemeController.instance.seedColor);
    final stage = Center(
      child: ColoredBox(
        color: Colors.black,
        child: error != null
          ? SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _initialize(refreshUri: true),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              ),
            )
          : value?.isInitialized != true
          ? Semantics(
              label: '正在加载 MV',
              child: const CircularProgressIndicator(),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final ratio = value!.aspectRatio;
                final width = constraints.maxWidth;
                final height = width / ratio;
                return SizedBox(
                  width: height <= constraints.maxHeight
                      ? width
                      : constraints.maxHeight * ratio,
                  height: height <= constraints.maxHeight
                      ? height
                      : constraints.maxHeight,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      VideoPlayer(controller!),
                      if (value.isBuffering)
                        Semantics(
                          label: '正在缓冲',
                          child: const CircularProgressIndicator(),
                        ),
                    ],
                  ),
                );
              },
            ),
      ),
    );
    return Theme(
      data: theme,
      child: PopScope(
        canPop: !_fullscreen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _fullscreen) _toggleFullscreen();
        },
        child: Scaffold(
          // 视频页统一纯黑背景（0x06070A 会在视频边缘露出色差），控件配色仍走应用主题。
          backgroundColor: Colors.black,
          appBar: _fullscreen
              ? null
              : AppBar(
                  title: Text(
                    widget.video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          body: _fullscreen
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleControls,
                      child: stage,
                    ),
                    if (_controlsVisible)
                      Positioned(
                        top: 0,
                        left: 0,
                        child: SafeArea(
                          child: IconButton(
                            tooltip: '退出全屏',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                            ),
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: _toggleFullscreen,
                          ),
                        ),
                      ),
                    if (_controlsVisible &&
                        error == null &&
                        value?.isInitialized == true)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: ColoredBox(
                          color: Colors.black54,
                          child: SafeArea(
                            top: false,
                            child: _controls(controller!),
                          ),
                        ),
                      ),
                  ],
                )
              : SafeArea(
                  child: Column(
                    children: [
                      Expanded(child: stage),
                      if (error == null && value?.isInitialized == true)
                        _controls(controller!),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            widget.video.artist,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
