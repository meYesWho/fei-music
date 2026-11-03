import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../adaptive_layout.dart';
import '../design_tokens.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/status_bar_overlay.dart';

const _agreementSections = <({String title, String body})>[
  (
    title: '1. 使用范围',
    body:
        '${AppConfig.appName}由开发者小飞提供，用于个人学习、技术研究与交流，'
        '仅限非商业用途。请勿将本应用或通过本应用获取的内容用于销售、盈利、公开传播或其他未经授权的用途。',
  ),
  (
    title: '2. 内容来源与权利',
    body:
        '本应用提供酷狗音乐、网易云音乐相关内容的访问及本地音乐播放功能。'
        '音乐、歌词、封面、商标等内容的权利归原作者、平台或其他权利人所有。'
        '使用本应用不代表您获得了相关内容的版权或任何额外授权。',
  ),
  (
    title: '3. 平台规则与付费内容',
    body:
        '请遵守适用法律及相关平台的服务协议。涉及会员、付费或受限制内容时，'
        '您应通过相应平台取得所需的订阅、购买资格或其他合法授权；'
        '本应用不能替代这些授权，也不允许借此绕过平台的访问限制。',
  ),
  (
    title: '4. 本地数据与网络服务',
    body:
        '应用会在设备上保存设置、登录凭据、歌单等数据，并按使用情况产生播放缓存和下载文件；'
        '本地音乐由您选择或授权访问。使用在线功能时，相关请求及必要的登录凭据、设备或内容信息'
        '会发送至所配置的接口服务，以完成相应操作，并可能由该服务与第三方平台交互，受其规则约束。'
        '请妥善保护设备与账号，可在设置中清理缓存，并自行管理下载文件。',
  ),
  (
    title: '5. 第三方服务与使用风险',
    body:
        '本应用为独立的学习交流项目，并非相关音乐平台的官方客户端。'
        '服务可用性、内容及接口可能由第三方调整，开发者不保证持续可用、内容完整或无错误。'
        '请在了解上述情况后使用；相关责任依法确定，不能通过本协议排除的法定责任不受影响。',
  ),
  (
    title: '6. 学习期限与停止使用',
    body:
        '请仅为学习交流而体验，并于下载安装后 24 小时内卸载本应用。'
        '如不同意本协议或完整免责声明，请立即停止使用并卸载。'
        '卸载后仍可能保留您另行保存的下载文件或导出内容，请自行检查与删除；'
        '学习用途或卸载期限均不替代版权授权，也不免除依法应承担的责任。',
  ),
];

const _disclaimerSections = <({String title, String body})>[
  (
    title: '项目性质',
    body:
        '${AppConfig.appName}是由开发者小飞提供的个人学习与技术交流项目，仅限非商业用途。'
        '请于下载安装后 24 小时内卸载；此约定并不构成对受版权保护内容的使用许可。',
  ),
  (
    title: '第三方平台与授权',
    body:
        '本应用并非酷狗音乐、网易云音乐等平台的官方产品。'
        '相关名称、标识和内容归各自权利人所有；接口可访问不代表已获得平台或权利人的授权、认可或合作。'
        '第三方服务及所使用接口的条款、隐私规则与可用性由对应服务提供方决定。',
  ),
  (
    title: '内容版权与付费权益',
    body:
        '歌曲、歌词、封面及其他内容的权利归原作者、平台或其他权利人所有。'
        '请支持正版，并自行确认播放、缓存、下载或使用本地文件所需的权利。'
        '会员、付费及其他受限制内容须取得相应订阅、购买资格或合法授权，'
        '不得借助本应用绕过限制、非法复制或传播。',
  ),
  (
    title: '本地存储与隐私',
    body:
        '应用按功能需要在设备上保存设置、登录凭据及歌单等数据，读取您选择或授权访问的本地音乐，'
        '并可能生成数据缓存、播放缓存和您主动下载的文件。'
        '在线请求可能包含必要的登录凭据、设备或内容信息，并发送至所配置的接口服务以完成相应操作，'
        '相关服务可能进一步访问第三方平台。'
        '请结合所使用服务的隐私规则决定是否使用；可退出登录、清理缓存并自行删除下载文件。'
        '卸载应用不一定会删除另行保存到公共目录的文件。',
  ),
  (
    title: '可用性与责任',
    body:
        '第三方接口、网络环境、平台政策和内容可能变化，应用可能出现无法播放、数据不完整或功能中断。'
        '请自行备份重要资料并依法使用。开发者不承诺服务持续可用或内容准确完整；'
        '使用中的权利义务与责任以适用法律为准，本声明不排除或限制法律规定不得免除的责任。',
  ),
  (
    title: '停止使用与权利保护',
    body:
        '若不同意上述说明，请停止使用并卸载本应用，同时检查、删除无需保留的下载和导出文件。'
        '如发现可能侵害他人权益的内容，请停止访问、保存或传播，并通过应用发布渠道向开发者反馈，'
        '以便核实处理。',
  ),
];

class UserAgreementPage extends StatelessWidget {
  const UserAgreementPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return StatusBarOverlay(
      brightness: colors.brightness,
      child: LiquidGlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            title: const Text('用户协议'),
          ),
          body: SafeArea(
            top: false,
            child: AdaptiveContentPadding(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: SettingsCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '欢迎使用${AppConfig.appName}。请在使用前阅读以下条款及完整免责声明。',
                            style: Theme.of(
                              context,
                            ).textTheme.bodyLarge?.copyWith(height: 1.7),
                          ),
                          const SizedBox(height: 24),
                          for (var i = 0; i < _agreementSections.length; i++)
                            _LegalParagraph(
                              key: ValueKey('agreement-section-${i + 1}'),
                              title: _agreementSections[i].title,
                              body: _agreementSections[i].body,
                            ),
                          TextButton.icon(
                            onPressed: () => showDisclaimerDialog(context),
                            icon: const Icon(Icons.open_in_new_rounded),
                            label: const Text('查看完整免责声明'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showDisclaimerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xxl),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 640,
            maxHeight: MediaQuery.sizeOf(context).height * .86,
          ),
          child: Scrollbar(
            child: SingleChildScrollView(
              key: const ValueKey('disclaimer-scroll'),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            '免责声明',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭免责声明',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  for (final section in _disclaimerSections)
                    _LegalParagraph(title: section.title, body: section.body),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('我已知晓'),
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

class _LegalParagraph extends StatelessWidget {
  const _LegalParagraph({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }
}
