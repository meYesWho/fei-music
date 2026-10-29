import '../models/music_models.dart';

/// Finds the last line starting at or before [position] in time-sorted lyrics.
/// Before the first timestamp, keep the first line visible as the player did.
int activeLyricIndexAt(List<LyricLine> lyrics, Duration position) {
  if (lyrics.isEmpty) return -1;
  var low = 0;
  var high = lyrics.length;
  while (low < high) {
    final middle = low + ((high - low) >> 1);
    if (lyrics[middle].time <= position) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low == 0 ? 0 : low - 1;
}
