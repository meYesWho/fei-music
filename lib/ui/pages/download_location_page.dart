import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/app_config.dart';
import '../../controllers/download_controller.dart';
import '../adaptive_layout.dart';
import '../widgets/liquid_glass_ui.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/status_bar_overlay.dart';
import '../widgets/toast.dart';

/// 下载位置设置页。
///
/// 只负责“存到哪儿”的选择与迁移确认，实际目录解析在 `DownloadService`。
class DownloadLocationPage extends StatefulWidget {
  const DownloadLocationPage({super.key, required this.downloads});

  final DownloadController downloads;

  @override
  State<DownloadLocationPage> createState() => _DownloadLocationPageState();
}

class _DownloadLocationPageState extends State<DownloadLocationPage> {
  String _effectivePath = '';
  bool _isFallback = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final status = await widget.downloads.downloadDirectoryStatus();
    if (!mounted) return;
    setState(() {
      _effectivePath = status.effectivePath;
      _isFallback = status.isFallback;
    });
  }

  /// 选择某个位置。自定义目录缺少路径时先让用户挑文件夹。
  Future<void> _onSelect(DownloadLocation location) async {
    if (_busy) return;
    if (location == AppConfig.downloadLocation) {
      if (location == DownloadLocation.custom) await _pickCustomDirectory();
      return;
    }
    if (location == DownloadLocation.custom &&
        widget.downloads.customDownloadPath == null) {
      await _pickCustomDirectory();
      return;
    }
    await _apply(location);
  }

  /// 让用户挑一个目录并校验可写性。
  Future<void> _pickCustomDirectory() async {
    try {
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: '选择下载目录',
      );
      if (path == null || path.isEmpty) return;
      if (!await _isWritable(path)) {
        if (mounted) Toast.error('该目录不可写，请换一个目录');
        return;
      }
      await _apply(DownloadLocation.custom, customPath: path);
    } catch (error) {
      if (mounted) Toast.error('无法打开目录选择器');
    }
  }

  Future<bool> _isWritable(String path) async {
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) await dir.create(recursive: true);
      final probe = File('$path/.ka_write_test');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 应用位置变更，并询问是否把已有下载一起搬过去。
  Future<void> _apply(DownloadLocation location, {String? customPath}) async {
    final completed = widget.downloads.downloadEntries
        .where((e) => e.status == DownloadStatus.downloaded)
        .length;

    var moveFiles = true;
    if (completed > 0) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('移动已有下载？'),
          content: Text(
            '已有 $completed 首歌曲保存在原位置。\n\n'
            '选择「移动」会把它们一起搬到新目录，期间不要退出应用；'
            '选择「仅切换」则旧文件留在原处，仍可播放。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('仅切换'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('移动'),
            ),
          ],
        ),
      );
      if (choice == null) return;
      moveFiles = choice;
    }

    setState(() => _busy = true);
    try {
      final result = await widget.downloads.setDownloadLocation(
        location,
        customPath: customPath,
        moveFiles: moveFiles,
      );
      if (!mounted) return;
      if (moveFiles && result.movedCount > 0) {
        Toast.success('已移动 ${result.movedCount} 个文件');
      } else {
        Toast.success('下载位置已更新');
      }
      await _refresh();
    } catch (error) {
      if (mounted) Toast.error('切换失败，请检查目录权限');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyPath() async {
    if (_effectivePath.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _effectivePath));
    if (mounted) Toast.success('路径已复制');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final location = AppConfig.downloadLocation;
    final completed = widget.downloads.downloadEntries
        .where((e) => e.status == DownloadStatus.downloaded)
        .length;

    return StatusBarOverlay(
      brightness: colorScheme.brightness,
      child: LiquidGlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            title: const Text('下载位置'),
          ),
          body: AdaptiveContentPadding(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const SettingsSectionHeader(title: '当前保存位置'),
                const SizedBox(height: 8),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.folder_open_rounded,
                      iconColor: colorScheme.primary,
                      title: _busy ? '正在处理…' : '实际路径',
                      subtitle: _effectivePath.isEmpty ? '读取中…' : _effectivePath,
                      onTap: _busy ? null : _copyPath,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                      child: Text(
                        '已下载 $completed 首 · 点击路径可复制',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_isFallback) ...[
                  const SizedBox(height: 10),
                  _Notice(
                    icon: Icons.warning_amber_rounded,
                    color: colorScheme.error,
                    text: '所选目录当前不可写，已临时保存到应用专属目录。'
                        '请检查系统「所有文件访问权限」后重新选择。',
                  ),
                ],
                const SizedBox(height: 20),
                const SettingsSectionHeader(title: '保存到'),
                const SizedBox(height: 8),
                SettingsCard(
                  children: [
                    _LocationTile(
                      icon: Icons.library_music_rounded,
                      title: DownloadLocation.music.title,
                      subtitle: '推荐。系统播放器、车机和其它音乐 App 能直接识别',
                      selected: location == DownloadLocation.music,
                      onTap: () => _onSelect(DownloadLocation.music),
                    ),
                    _divider(),
                    _LocationTile(
                      icon: Icons.download_rounded,
                      title: DownloadLocation.download.title,
                      subtitle: '和其它下载文件放在一起，方便统一管理',
                      selected: location == DownloadLocation.download,
                      onTap: () => _onSelect(DownloadLocation.download),
                    ),
                    _divider(),
                    _LocationTile(
                      icon: Icons.create_new_folder_rounded,
                      title: DownloadLocation.custom.title,
                      subtitle:
                          widget.downloads.customDownloadPath ??
                          '选择一个文件夹（例如 SD 卡或外接存储）',
                      selected: location == DownloadLocation.custom,
                      onTap: () => _onSelect(DownloadLocation.custom),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Notice(
                  icon: Icons.info_outline_rounded,
                  color: colorScheme.onSurfaceVariant,
                  text: Platform.isAndroid
                      ? '写入公共目录需要「所有文件访问权限」。若系统未授权，'
                          '下载会自动落到应用专属目录，卸载应用会一并删除。'
                      : '下载文件保存在应用文档目录，可通过系统「文件」App 访问。',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider() => const Divider(height: 1, indent: 18, endIndent: 18);
}

/// 位置选项行（单选）。
class _LocationTile extends StatelessWidget {
  const _LocationTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: selected ? colorScheme.primary : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.outlineVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 提示条。
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
