import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/models/music_models.dart';

void main() {
  for (final source in SongSource.values) {
    test('cached song retains $source for restored playback', () {
      final song = Song(
        id: 'id',
        title: 'Track',
        artist: 'Artist',
        hash: 'hash',
        source: source,
      );
      expect(Song.fromCache(song.toCache()).source, source);
    });
  }
  for (final path in [
    '/var/mobile/Documents/track.mp3',
    r'C:\Music\track.mp3',
    'content://media/audio/12',
  ]) {
    test('legacy local path $path is not restored as a remote track', () {
      expect(
        Song.fromCache({'id': path, 'hash': path}).source,
        SongSource.local,
      );
    });
  }
  test('legacy remote song keeps the default source', () {
    expect(
      Song.fromCache({'id': '12345', 'hash': 'ABCDEF'}).source,
      SongSource.kugou,
    );
  });
}
