import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/services/mv_service.dart';
import 'package:kgka_music_hl/ui/widgets/mv_playback.dart';

class _Service extends MvService {
  _Service() : super(ApiClient());
  final result = Completer<Uri>();
  @override
  Future<Uri> playbackUri(MusicVideo video) => result.future;
}

void main() {
  test(
    'leaving the MV page during resolution does not pause or open video',
    () async {
      final service = _Service();
      var active = true;
      var pauses = 0;
      final opening = playMusicVideo(
        service: service,
        video: const MusicVideo(
          id: 'one',
          hash: 'mv',
          title: '歌曲',
          artist: '歌手',
        ),
        onBeforePlay: () async {
          pauses++;
        },
        isActive: () => active,
      );
      active = false;
      service.result.complete(Uri.parse('https://video.example.com/mv.mp4'));
      await opening;
      expect(pauses, 0);
    },
  );
}
