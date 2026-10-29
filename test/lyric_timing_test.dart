import 'dart:collection';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/core/lyric_timing.dart';
import 'package:kgka_music_hl/models/music_models.dart';

class CountingLyrics extends ListBase<LyricLine> {
  CountingLyrics(this.lines);
  final List<LyricLine> lines;
  int reads = 0;
  @override
  int get length => lines.length;
  @override
  set length(int value) => throw UnsupportedError('read only');
  @override
  LyricLine operator [](int index) {
    reads++;
    return lines[index];
  }

  @override
  void operator []=(int index, LyricLine value) =>
      throw UnsupportedError('read only');
}

void main() {
  final lyrics = [
    for (final ms in [100, 200, 200, 500])
      LyricLine(
        time: Duration(milliseconds: ms),
        text: '$ms',
      ),
  ];
  test('lookup preserves boundaries, duplicate timing and backwards seeks', () {
    expect(activeLyricIndexAt([], Duration.zero), -1);
    for (final (ms, expected) in [
      (0, 0),
      (100, 0),
      (200, 2),
      (499, 2),
      (900, 3),
      (150, 0),
    ]) {
      expect(activeLyricIndexAt(lyrics, Duration(milliseconds: ms)), expected);
    }
  });
  test('long lyrics require logarithmic rather than full-list scans', () {
    final lines = CountingLyrics(
      List.generate(
        4096,
        (i) => LyricLine(
          time: Duration(milliseconds: i * 100),
          text: '$i',
        ),
      ),
    );
    expect(activeLyricIndexAt(lines, const Duration(days: 1)), 4095);
    expect(lines.reads, lessThanOrEqualTo(13));
  });
}
