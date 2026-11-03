import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_lyric/core/lyric_style.dart';

/// Keep lyric scrolling and karaoke timing without scaling or flipping lines.
LyricStyle lyricStyleWithoutLineTransitions(
  LyricStyle style, {
  bool reduceMotion = false,
}) => style.copyWith(
  enableSwitchAnimation: false,
  switchEnterDuration: Duration.zero,
  switchExitDuration: Duration.zero,
  scrollDuration: reduceMotion ? Duration.zero : style.scrollDuration,
  scrollDurationMap: reduceMotion ? const {} : style.scrollDurations,
  scrollAnimationBuilder: reduceMotion
      ? (_) => const LyricScrollAnimationConfig(
          duration: Duration.zero,
          curve: Curves.linear,
        )
      : style.scrollAnimationBuilder,
);

/// The word currently being sung. Untimed or inconsistent text uses the line.
TextSelection? lyricGlowSelection(LyricLine line, Duration position) {
  final words = line.words;
  if (words == null ||
      words.isEmpty ||
      words.map((word) => word.text).join() != line.text ||
      !words.any((word) => word.end != null && word.end! > word.start)) {
    return TextSelection(baseOffset: 0, extentOffset: line.text.length);
  }
  var offset = 0;
  for (final word in words) {
    final end = word.end;
    if (position >= word.start && end != null && position < end) {
      return TextSelection(
        baseOffset: offset,
        extentOffset: offset + word.text.length,
      );
    }
    offset += word.text.length;
  }
  return null;
}
