import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

import '../../services/comment_image_service.dart';
import 'retryable_network_image.dart';
import 'toast.dart';

/// 评论缩略图与原比例预览，共用长按保存交互。
class CommentImages extends StatefulWidget {
  const CommentImages({
    super.key,
    required this.urls,
    this.saveImage = CommentImageService.save,
  });

  final List<String> urls;
  final Future<bool> Function(String) saveImage;

  @override
  State<CommentImages> createState() => _CommentImagesState();
}

class _CommentImagesState extends State<CommentImages> {
  bool _saving = false;

  Future<void> _confirmSave(BuildContext context, String url) async {
    if (_saving) return;
    _saving = true;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('保存图片？'),
          content: const Text('是否将这张图片保存到设备？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      Toast.info('正在保存图片…');
      final saved = await widget.saveImage(url);
      if (!saved) return;
      Toast.success('图片已保存');
    } on CommentImageSaveException catch (error) {
      Toast.error(error.message);
    } on GalException catch (error) {
      Toast.error(switch (error.type) {
        GalExceptionType.accessDenied => '请在系统设置中允许保存图片到相册',
        GalExceptionType.notEnoughSpace => '设备空间不足，无法保存图片',
        GalExceptionType.notSupportedFormat => '暂不支持保存此图片格式',
        GalExceptionType.unexpected => '保存失败，请稍后重试',
      });
    } catch (_) {
      Toast.error('保存失败，请检查网络或相册权限后重试');
    } finally {
      _saving = false;
    }
  }

  void _showImage(String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => GestureDetector(
        onTap: () => Navigator.of(dialogContext).pop(),
        onLongPress: () => _confirmSave(dialogContext, url),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: InteractiveViewer(
                maxScale: 4,
                child: RetryableNetworkImage(
                  url: url,
                  original: true,
                  fit: BoxFit.contain,
                  placeholderBuilder: (_) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 48,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final url in widget.urls.take(6))
        GestureDetector(
          onTap: () => _showImage(url),
          onLongPress: () => _confirmSave(context, url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: RetryableNetworkImage(
              url: url,
              width: 96,
              height: 96,
              cacheWidth: 192,
              cacheHeight: 192,
              placeholderBuilder: (context) => Container(
                width: 96,
                height: 96,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Icon(
                  Icons.broken_image_outlined,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
