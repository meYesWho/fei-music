import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../design_tokens.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/auth_controller.dart';
import '../../services/app_haptics.dart';
import '../../services/login_failure.dart';
import '../../models/music_models.dart';
import '../../services/music_api.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.auth, required this.api});

  final AuthController auth;
  final MusicApi api;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with WidgetsBindingObserver {
  final _mobileController = TextEditingController();
  final _codeController = TextEditingController();
  final _mobileFocus = FocusNode();
  final _codeFocus = FocusNode();
  final _mobilePattern = RegExp(r'^\d{11}$');

  Timer? _codeTimer;
  String? _localError;
  int _codeSeconds = 0;

  var _tabIndex = 0;
  QrCodeInfo? _qrCode;
  String _qrStatusText = '';
  bool _qrLoading = false;
  bool _qrExpired = false;
  Timer? _qrPollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (_codeFocus.hasFocus) {
        _codeFocus.unfocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _codeFocus.requestFocus();
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codeTimer?.cancel();
    _qrPollTimer?.cancel();
    _mobileController.dispose();
    _codeController.dispose();
    _mobileFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _showErrorDialog(String message) async {
    if (!mounted || message.trim().isEmpty) return;
    final failure = LoginFailure.fromMessage(message);
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          icon: Icon(
            Icons.error_outline_rounded,
            color: colorScheme.error,
            size: 38,
          ),
          title: Text(
            failure.title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Text(
              failure.message,
              style: TextStyle(
                fontSize: 15,
                height: 1.65,
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('我知道了'),
            ),
          ],
        );
      },
    );
  }

  static final _registrationUrl = Uri.https('www.kugou.com', '/reg/web/');
  bool _openingRegistration = false;

  Future<void> _openRegistration() async {
    if (_openingRegistration) return;
    FocusScope.of(context).unfocus();
    setState(() => _openingRegistration = true);
    try {
      await _openRegistrationWebsite();
    } finally {
      if (mounted) setState(() => _openingRegistration = false);
    }
  }

  Future<void> _openRegistrationWebsite() async {
    var opened = false;
    try {
      opened = await launchUrl(
        _registrationUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // A missing browser or platform launcher still leaves a usable link.
    }
    if (opened || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('无法打开酷狗注册页面'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('请复制酷狗注册页面链接到浏览器打开，完成注册后，再返回本软件登录。'),
              const SizedBox(height: 12),
              SelectableText(_registrationUrl.toString()),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: _registrationUrl.toString()),
              );
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            },
            child: const Text('复制链接'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendCode() async {
    if (_codeSeconds > 0) return;

    final mobile = _mobileController.text.replaceAll(RegExp(r'\D'), '');
    if (!_mobilePattern.hasMatch(mobile)) {
      setState(() => _localError = '请输入正确的手机号');
      _mobileFocus.requestFocus();
      return;
    }

    setState(() => _localError = null);
    try {
      await widget.auth.sendCode(mobile);
      if (!mounted) return;

      if (widget.auth.errorMessage != null &&
          widget.auth.errorMessage!.isNotEmpty) {
        _showErrorDialog(widget.auth.errorMessage!);
      } else {
        _startCodeCountdown();
        _codeFocus.requestFocus();
      }
    } catch (e) {
      if (!mounted) return;
      _showErrorDialog(e.toString());
    }
  }

  void _startCodeCountdown() {
    _codeTimer?.cancel();
    setState(() => _codeSeconds = 60);
    _codeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_codeSeconds <= 1) {
        timer.cancel();
        setState(() => _codeSeconds = 0);
        return;
      }

      setState(() => _codeSeconds--);
    });
  }

  Future<void> _login() async {
    final mobile = _mobileController.text.replaceAll(RegExp(r'\D'), '');
    final code = _codeController.text.replaceAll(RegExp(r'\D'), '');
    if (!_mobilePattern.hasMatch(mobile)) {
      setState(() => _localError = '请输入正确的手机号');
      _mobileFocus.requestFocus();
      return;
    }
    if (code.isEmpty) {
      setState(() => _localError = '请输入验证码');
      _codeFocus.requestFocus();
      return;
    }

    setState(() => _localError = null);
    try {
      final result = await widget.auth.login(mobile, code);
      if (!mounted) return;

      if (widget.auth.errorMessage != null &&
          widget.auth.errorMessage!.isNotEmpty) {
        _showErrorDialog(widget.auth.errorMessage!);
        return;
      }

      if (result?.requiresUserSelection == true) {
        await _showAccountSelection(
          result!.accounts,
          mobile,
          code,
          result.message,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showErrorDialog(e.toString());
    }
  }

  Future<void> _showAccountSelection(
    List<MobileLoginAccount> accounts,
    String mobile,
    String code,
    String? message,
  ) async {
    if (accounts.isEmpty) {
      return;
    }

    final selected = await showModalBottomSheet<MobileLoginAccount>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) =>
          _AccountSelectionSheet(accounts: accounts, message: message),
    );
    if (!mounted || selected == null) {
      return;
    }
    try {
      await widget.auth.login(mobile, code, userId: selected.userId);
      if (!mounted) return;
      if (widget.auth.errorMessage != null &&
          widget.auth.errorMessage!.isNotEmpty) {
        _showErrorDialog(widget.auth.errorMessage!);
      }
    } catch (e) {
      if (!mounted) return;
      _showErrorDialog(e.toString());
    }
  }

  Future<void> _loadQrCode() async {
    _qrPollTimer?.cancel();
    setState(() {
      _qrCode = null;
      _qrStatusText = '获取二维码中...';
      _qrLoading = true;
      _qrExpired = false;
    });
    try {
      final qr = await widget.api.getQrCode();
      if (!mounted) return;
      setState(() {
        _qrCode = qr;
        _qrLoading = false;
        _qrStatusText = '请使用酷狗音乐App扫码';
      });
      _startQrPolling(qr.key);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _qrLoading = false;
        _qrStatusText = '获取二维码失败，点击重试';
        _qrExpired = true;
      });
      _showErrorDialog('获取二维码失败：$e');
    }
  }

  void _startQrPolling(String key) {
    _qrPollTimer?.cancel();
    _qrPollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final result = await widget.api.checkQrStatus(key);
        if (!mounted) return;
        if (result.isSuccess) {
          _qrPollTimer?.cancel();
          final session = LoginSession(
            userId: result.userId ?? '',
            token: result.token ?? '',
            nickname: result.nickname,
            avatarUrl: result.avatar,
          );
          try {
            await widget.auth.loginWithSession(session);
            if (!mounted) return;
            if (widget.auth.errorMessage != null &&
                widget.auth.errorMessage!.isNotEmpty) {
              _showErrorDialog(widget.auth.errorMessage!);
            }
          } catch (e) {
            if (!mounted) return;
            _showErrorDialog('扫码登录处理失败：$e');
          }
          return;
        }
        if (result.isExpired) {
          _qrPollTimer?.cancel();
          setState(() {
            _qrStatusText = '二维码已过期，点击刷新';
            _qrExpired = true;
          });
          return;
        }
        setState(() {
          _qrStatusText = result.isWaitingForConfirm
              ? '扫码成功，请在手机上确认'
              : '请使用酷狗音乐App扫码';
        });
      } catch (_) {
        if (!mounted) return;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _LoginPalette.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: _LoginPalette.primary,
          onPrimary: Colors.white,
          surface: _LoginPalette.panel,
          onSurface: _LoginPalette.text,
          onSurfaceVariant: _LoginPalette.muted,
          surfaceContainer: const Color(0xFFF0F5FF),
          surfaceContainerHighest: const Color(0xFFE6EDF8),
          outlineVariant: const Color(0xFFBBC9DC),
          error: const Color(0xFFB32643),
        );
    return Theme(
      data: theme.copyWith(colorScheme: scheme, brightness: Brightness.light),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: _LoginPalette.background,
        ),
        child: Scaffold(
          backgroundColor: _LoginPalette.background,
          body: Stack(
            children: [
              const Positioned.fill(child: _AuroraBackground()),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 860;
                    final compact = !wide;
                    final keyboardVisible =
                        MediaQuery.viewInsetsOf(context).bottom > 0;
                    final gutter = constraints.maxWidth < 380 ? 20.0 : 28.0;
                    final form = ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            key: const ValueKey('login-card'),
                            padding: EdgeInsets.all(
                              compact
                                  ? 14
                                  : (constraints.maxWidth < 380 ? 18 : 24),
                            ),
                            decoration: BoxDecoration(
                              color: _LoginPalette.panel.withValues(alpha: .88),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: const Color(0xFFD6E2F0),
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x122B5280),
                                  blurRadius: 36,
                                  offset: Offset(0, 16),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _LoginTabBar(
                                  selectedIndex: _tabIndex,
                                  onChanged: (i) {
                                    setState(() => _tabIndex = i);
                                    if (i == 1) _loadQrCode();
                                  },
                                ),
                                SizedBox(height: compact ? 8 : 24),
                                if (_tabIndex == 0)
                                  _LoginForm(
                                    auth: widget.auth,
                                    codeController: _codeController,
                                    codeFocus: _codeFocus,
                                    codeSeconds: _codeSeconds,
                                    errorText:
                                        _localError ?? widget.auth.errorMessage,
                                    mobileController: _mobileController,
                                    mobileFocus: _mobileFocus,
                                    onLogin: _login,
                                    onSendCode: _sendCode,
                                  )
                                else
                                  _QrLoginForm(
                                    qrCode: _qrCode,
                                    isLoading: _qrLoading,
                                    statusText: _qrStatusText,
                                    isExpired: _qrExpired,
                                    onRefresh: _loadQrCode,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                    final content = wide
                        ? Row(
                            children: [
                              const Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(right: 56),
                                  child: _LoginHeader(expanded: true),
                                ),
                              ),
                              Expanded(child: form),
                            ],
                          )
                        : form;
                    return SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 56 : gutter,
                        vertical: 16,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, constraints.maxHeight - 32),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!wide && !keyboardVisible) ...[
                                const _LoginHeader(compact: true),
                                const SizedBox(height: 24),
                              ],
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 1100,
                                ),
                                child: content,
                              ),
                              const SizedBox(height: 16),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: wide ? 720 : 440,
                                ),
                                child: _RegistrationNotice(
                                  opening: _openingRegistration,
                                  onRegister: _openRegistration,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegistrationNotice extends StatelessWidget {
  const _RegistrationNotice({required this.opening, required this.onRegister});

  final bool opening;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF9F2946);
    return Container(
      key: const ValueKey('registration-notice'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF5F6), Color(0xFFF8F3FC)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: const Color(0xFFEED7E0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: ink),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  '温馨提示',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '基于酷狗音乐开发。已有酷狗音乐账号可直接登录；尚未注册的用户，请先前往酷狗音乐注册，再使用该账号登录。',
            style: TextStyle(fontSize: 12, height: 1.55, color: ink),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              const Text(
                '还没有账号？',
                style: TextStyle(fontSize: 12, color: _LoginPalette.muted),
              ),
              TextButton.icon(
                key: const ValueKey('registration-button'),
                onPressed: opening ? null : onRegister,
                icon: const Icon(Icons.open_in_new_rounded, size: 14),
                label: Text(
                  opening ? '正在打开…' : '前往酷狗注册',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _LoginPalette.violet,
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _LoginPalette.violet,
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '本项目仅供学习交流使用。\n'),
                TextSpan(
                  text: '请勿用于商业用途',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            style: TextStyle(fontSize: 12, height: 1.55, color: ink),
          ),
        ],
      ),
    );
  }
}

abstract final class _LoginPalette {
  static const background = Color(0xFFF7F3FF);
  static const panel = Color(0xFFFFFFFF);
  static const primary = Color(0xFF087E9A);
  static const violet = Color(0xFF7164C6);
  static const buttonStart = Color(0xFFD6C6F6);
  static const buttonViolet = Color(0xFFE5D9FA);
  static const text = Color(0xFF172E49);
  static const muted = Color(0xFF526781);
}

class _LoginHeader extends StatelessWidget {
  const _LoginHeader({this.expanded = false, this.compact = false});
  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: ClipOval(
              child: Image.asset(
                'lib/assets/logo.png',
                width: 72,
                height: 72,
                cacheWidth: 216,
                cacheHeight: 216,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '慧声飞扬',
            style: TextStyle(
              fontSize: 28,
              height: 1.2,
              letterSpacing: 2,
              color: _LoginPalette.text,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            '让喜欢的音乐，陪你每一刻。',
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: _LoginPalette.muted,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: expanded
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: expanded ? 96 : 72,
            child: ClipOval(
              child: Image.asset(
                'lib/assets/logo.png',
                fit: BoxFit.contain,
                cacheWidth: 240,
                cacheHeight: 240,
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 16 : 20),
        Text(
          '慧声飞扬',
          textAlign: expanded ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            fontSize: expanded ? 48 : 34,
            height: 1.2,
            letterSpacing: 3,
            color: _LoginPalette.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '让喜欢的音乐，陪你每一刻。',
          textAlign: expanded ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            fontSize: expanded ? 20 : 14,
            height: 1.6,
            color: _LoginPalette.muted,
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 24),
          const Text(
            'YOUR MUSIC. YOUR MOMENT.',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 2,
              color: _LoginPalette.muted,
            ),
          ),
        ],
      ],
    );
  }
}

class _AuroraBackground extends StatefulWidget {
  const _AuroraBackground();
  @override
  State<_AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<_AuroraBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    final active =
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (active) {
      if (!_motion.isAnimating) _motion.repeat();
    } else {
      _motion.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncMotion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(painter: _AuroraPainter(_motion)),
    ),
  );
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.motion) : super(repaint: motion);
  final Animation<double> motion;
  @override
  void paint(Canvas canvas, Size size) {
    final phase = motion.value * math.pi * 2;
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = _LoginPalette.background);
    void glow(Offset center, double width, double height, Color color) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(width, height);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .28),
              color.withValues(alpha: .09),
              color.withValues(alpha: 0),
            ],
            stops: const [0, .5, 1],
          ).createShader(const Rect.fromLTWH(-1, -1, 2, 2)),
      );
      canvas.restore();
    }

    glow(
      Offset(size.width * (.12 + .1 * math.sin(phase)), size.height * .2),
      size.width * .85,
      size.height * .6,
      const Color(0xFFAB7EF0),
    );
    glow(
      Offset(
        size.width * (.94 + .08 * math.cos(phase)),
        size.height * (.6 + .08 * math.sin(phase)),
      ),
      size.width * .75,
      size.height * .65,
      const Color(0xFF885CF6),
    );
    glow(
      Offset(size.width * (.6 + .08 * math.sin(phase)), size.height * .08),
      size.width * .42,
      size.height * .28,
      const Color(0xFF71C8D9),
    );
    final path = Path();
    for (var i = 0; i <= 60; i++) {
      final t = i / 60;
      final x = size.width * t;
      final y = size.height * (.28 + .075 * math.sin(t * 5 + phase));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          colors: [
            _LoginPalette.primary.withValues(alpha: 0),
            _LoginPalette.primary.withValues(alpha: .18),
            _LoginPalette.violet.withValues(alpha: .12),
            _LoginPalette.violet.withValues(alpha: 0),
          ],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_AuroraPainter oldDelegate) =>
      oldDelegate.motion != motion;
}

class _LoginForm extends StatelessWidget {
  const _LoginForm({
    required this.auth,
    required this.codeController,
    required this.codeFocus,
    required this.codeSeconds,
    required this.errorText,
    required this.mobileController,
    required this.mobileFocus,
    required this.onLogin,
    required this.onSendCode,
  });

  final AuthController auth;
  final TextEditingController codeController;
  final FocusNode codeFocus;
  final int codeSeconds;
  final String? errorText;
  final TextEditingController mobileController;
  final FocusNode mobileFocus;
  final VoidCallback onLogin;
  final VoidCallback onSendCode;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isBusy = auth.isLoading;
    final canSendCode = !isBusy && codeSeconds == 0;
    void activateLogin() {
      if (isBusy) return;
      unawaited(AppHaptics.lightImpact());
      onLogin();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LoginTextField(
          controller: mobileController,
          focusNode: mobileFocus,
          icon: Icons.phone_iphone_rounded,
          hintText: '手机号',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          enabled: !isBusy,
          maxLength: 11,
          autofillHints: const [AutofillHints.telephoneNumber],
          onSubmitted: (_) => codeFocus.requestFocus(),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth /
                    MediaQuery.textScalerOf(context).scale(1) <
                270;
            final code = _LoginTextField(
              controller: codeController,
              focusNode: codeFocus,
              icon: Icons.password_rounded,
              hintText: '验证码',
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              enabled: !isBusy,
              maxLength: 8,
              autofillHints: const [AutofillHints.oneTimeCode],
              onSubmitted: (_) => activateLogin(),
            );
            final send = _CodeButton(
              enabled: canSendCode,
              label: codeSeconds > 0 ? '${codeSeconds}s' : '获取验证码',
              onTap: onSendCode,
            );
            return stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      code,
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerRight, child: send),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: code),
                      const SizedBox(width: 10),
                      send,
                    ],
                  );
          },
        ),
        const SizedBox(height: 12),
        _PrimaryLoginButton(isLoading: isBusy, onTap: activateLogin),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: errorText == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey(errorText),
                  padding: const EdgeInsets.only(top: 14),
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer.withValues(
                          alpha: .32,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colorScheme.error.withValues(alpha: .25),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 20,
                            color: colorScheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              LoginFailure.fromMessage(errorText!).message,
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.error,
                                height: 1.6,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _AccountSelectionSheet extends StatelessWidget {
  const _AccountSelectionSheet({required this.accounts, this.message});

  final List<MobileLoginAccount> accounts;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '选择登录账号',
              style: textTheme.titleLarge?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message ?? '该手机号绑定了多个账号，请选择要登录的账号',
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: accounts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final account = accounts[index];
                  return _AccountOptionTile(account: account);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountOptionTile extends StatelessWidget {
  const _AccountOptionTile({required this.account});

  final MobileLoginAccount account;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () {
          unawaited(AppHaptics.selectionClick());
          Navigator.of(context).pop(account);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: colorScheme.primary.withValues(alpha: .12),
                backgroundImage: account.avatarUrl != null
                    ? NetworkImage(account.avatarUrl!)
                    : null,
                child: account.avatarUrl == null
                    ? Text(
                        account.displayName.substring(0, 1),
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (account.subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        account.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'UID ${account.userId}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginTextField extends StatelessWidget {
  const _LoginTextField({
    required this.controller,
    required this.focusNode,
    required this.icon,
    required this.hintText,
    required this.keyboardType,
    required this.textInputAction,
    required this.enabled,
    required this.maxLength,
    required this.autofillHints,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final IconData icon;
  final String hintText;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final bool enabled;
  final int maxLength;
  final Iterable<String> autofillHints;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: focusNode,
      builder: (context, _) {
        final focused = focusNode.hasFocus;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: focused
                ? colorScheme.primary.withValues(alpha: .08)
                : colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: focused ? colorScheme.primary : colorScheme.outlineVariant,
              width: focused ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: focused
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  autofillHints: autofillHints,
                  keyboardType: keyboardType,
                  textInputAction: textInputAction,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(maxLength),
                  ],
                  cursorColor: colorScheme.primary,
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    labelText: hintText,
                    hintText: hintText,
                    labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
                    floatingLabelStyle: TextStyle(color: colorScheme.primary),
                    hintStyle: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                    counterText: '',
                  ),
                  onSubmitted: onSubmitted,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CodeButton extends StatelessWidget {
  const _CodeButton({
    required this.enabled,
    required this.label,
    required this.onTap,
  });
  final bool enabled;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(104, 52),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: enabled
            ? () {
                unawaited(AppHaptics.lightImpact());
                onTap();
              }
            : null,
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _PrimaryLoginButton extends StatelessWidget {
  const _PrimaryLoginButton({required this.isLoading, required this.onTap});
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [_LoginPalette.buttonStart, _LoginPalette.buttonViolet],
        ),
        boxShadow: [
          if (!isLoading)
            BoxShadow(
              color: _LoginPalette.primary.withValues(alpha: .16),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: _LoginPalette.text,
          disabledBackgroundColor: const Color(0xFFBBC9DC),
          minimumSize: const Size.fromHeight(50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: isLoading ? null : onTap,
        child: isLoading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _LoginPalette.text,
                ),
              )
            : const Text(
                '登录',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

class _LoginTabBar extends StatelessWidget {
  const _LoginTabBar({required this.selectedIndex, required this.onChanged});
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final entry in ['手机号登录', '扫码登录'].indexed)
            Expanded(
              child: Semantics(
                selected: entry.$1 == selectedIndex,
                child: TextButton(
                  onPressed: () {
                    if (entry.$1 != selectedIndex) {
                      unawaited(AppHaptics.selectionClick());
                    }
                    onChanged(entry.$1);
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    foregroundColor: entry.$1 == selectedIndex
                        ? _LoginPalette.text
                        : scheme.onSurfaceVariant,
                    backgroundColor: entry.$1 == selectedIndex
                        ? _LoginPalette.buttonStart
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    entry.$2,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QrLoginForm extends StatelessWidget {
  const _QrLoginForm({
    required this.qrCode,
    required this.isLoading,
    required this.statusText,
    required this.isExpired,
    required this.onRefresh,
  });

  final QrCodeInfo? qrCode;
  final bool isLoading;
  final String statusText;
  final bool isExpired;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: .5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              Padding(
                padding: const EdgeInsets.all(60),
                child: CircularProgressIndicator(color: colorScheme.primary),
              )
            else if (qrCode != null && qrCode!.imageUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: _QrImage(
                  imageUrl: qrCode!.imageUrl,
                  size: 200,
                  fallbackColor: colorScheme.surfaceContainerHighest,
                  iconColor: colorScheme.onSurfaceVariant,
                ),
              )
            else
              Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(
                  Icons.qr_code_2_rounded,
                  size: 80,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 24),
            Text(
              statusText,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: isExpired
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (isExpired) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () {
                  unawaited(AppHaptics.lightImpact());
                  onRefresh();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('刷新二维码'),
                style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 渲染二维码图片。
///
/// 后端 `/login/qr/key` 返回的 `qrcode_img` 是 `data:image/png;base64,...`
/// 形式的 data URI，[Image.network] 无法直接加载，会触发 "Width is zero"
/// 渲染警告并导致二维码不显示。这里自动识别 data URI 并走 [Image.memory]，
/// 普通 http(s) URL 仍走 [Image.network]。
///
/// 深色模式下，二维码 PNG 的「白」区域通常是透明的，会透出近黑的底层，
/// 导致手机无法识别。因此在图片下方垫一层纯白背景，确保对比度足够。
class _QrImage extends StatelessWidget {
  const _QrImage({
    required this.imageUrl,
    required this.size,
    required this.fallbackColor,
    required this.iconColor,
  });

  final String imageUrl;
  final double size;
  final Color fallbackColor;
  final Color iconColor;

  /// 包装二维码图片，垫白色背景确保深色模式下可识别。
  Widget withWhiteBackground(Widget image) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: image,
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fallbackColor,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Icon(Icons.qr_code_2_rounded, size: 80, color: iconColor),
    );

    final uri = Uri.tryParse(imageUrl);
    if (uri == null) return fallback();

    // data:image/png;base64,... -> 解码字节后用 Image.memory 渲染
    final data = uri.data;
    if (data != null) {
      final bytes = data.contentAsBytes();
      if (bytes.isEmpty) return fallback();
      return withWhiteBackground(
        Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }

    return withWhiteBackground(
      Image.network(
        imageUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback(),
      ),
    );
  }
}
