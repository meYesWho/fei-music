import 'dart:async';

import 'package:flutter/material.dart';

import '../pages/mv_player_page.dart';

import '../../core/api_client.dart';
import '../../services/mv_service.dart';
import 'toast.dart';

bool _openingMusicVideo = false;

/// Shared by MV browsing and per-song actions; resolve before pausing music.
Future<void> playMusicVideo({
  required BuildContext context,
  required MvService service,
  required MusicVideo video,
  Future<void> Function()? onBeforePlay,
  bool Function()? isActive,
}) async {
  if (_openingMusicVideo) return;
  _openingMusicVideo = true;
  try {
    final uri = await service.playbackUri(video);
    if (!context.mounted || isActive?.call() == false) return;
    await onBeforePlay?.call();
    if (!context.mounted || isActive?.call() == false) return;
    unawaited(
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          builder: (_) => MvPlayerPage(
            video: video,
            uri: uri,
            resolveUri: () => service.playbackUri(video),
          ),
        ),
      ),
    );
  } catch (error) {
    if (!context.mounted || isActive?.call() == false) return;
    Toast.error(error is ApiException ? error.message : 'MV 打开失败，请稍后重试');
  } finally {
    _openingMusicVideo = false;
  }
}
