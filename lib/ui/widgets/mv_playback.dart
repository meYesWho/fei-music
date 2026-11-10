import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../services/mv_service.dart';
import 'toast.dart';

bool _openingMusicVideo = false;

/// Shared by MV browsing and per-song actions; resolve before pausing music.
Future<void> playMusicVideo({
  required MvService service,
  required MusicVideo video,
  Future<void> Function()? onBeforePlay,
  bool Function()? isActive,
}) async {
  if (_openingMusicVideo) return;
  _openingMusicVideo = true;
  try {
    final uri = await service.playbackUri(video);
    if (isActive?.call() == false) return;
    await onBeforePlay?.call();
    if (isActive?.call() == false) return;
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw ApiException('无法打开播放器，请检查浏览器或视频应用');
    }
  } catch (error) {
    if (isActive?.call() == false) return;
    Toast.error(error is ApiException ? error.message : 'MV 打开失败，请稍后重试');
  } finally {
    _openingMusicVideo = false;
  }
}
