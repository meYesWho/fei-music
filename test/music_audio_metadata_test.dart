import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kgka_music_hl/services/music_audio_handler.dart';

class _DurationPlayer extends AudioPlayer {
  final durations = StreamController<Duration?>.broadcast();
  @override
  Stream<Duration?> get durationStream => durations.stream;
  @override
  Future<void> dispose() async {
    await durations.close();
    await super.dispose();
  }
}

class _Handler extends MusicAudioHandler {
  @override
  // ignore: overridden_fields
  final _DurationPlayer audioPlayer = _DurationPlayer();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('lock screen duration follows the decoded audio duration', (
    tester,
  ) async {
    final handler = _Handler();
    handler.mediaItem.add(const MediaItem(id: 'a', title: 'Song'));
    handler.audioPlayer.durations.add(const Duration(seconds: 180));
    await tester.pump();
    expect(handler.mediaItem.value!.duration, const Duration(seconds: 180));
    unawaited(handler.close());
    await tester.pump();
  });
}
