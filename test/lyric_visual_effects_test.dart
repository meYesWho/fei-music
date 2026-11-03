import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/core/lyric_model.dart';
import 'package:flutter_lyric/core/lyric_styles.dart';
import 'package:kgka_music_hl/core/lyric_visual_effects.dart';

void main() {
  test('lyrics retain layout and highlighting without line transitions', () {
    final original = LyricStyles.default1;
    final style = lyricStyleWithoutLineTransitions(original);
    expect(style.enableSwitchAnimation, isFalse);
    expect(style.switchEnterDuration, Duration.zero);
    expect(style.switchExitDuration, Duration.zero);
    expect(style.lineGap, original.lineGap);
    expect(style.activeHighlightColor, original.activeHighlightColor);
    expect(style.translationStyle, original.translationStyle);
    expect(
      lyricStyleWithoutLineTransitions(
        original,
        reduceMotion: true,
      ).scrollDuration,
      Duration.zero,
    );
  });

  test('glow follows the sung word and disappears during a timing gap', () {
    final line = LyricLine(
      start: Duration.zero,
      end: const Duration(seconds: 5),
      text: 'Hello world',
      words: [
        LyricWord(
          text: 'Hello ',
          start: Duration.zero,
          end: const Duration(seconds: 1),
        ),
        LyricWord(
          text: 'world',
          start: const Duration(seconds: 2),
          end: const Duration(seconds: 3),
        ),
      ],
    );
    expect(
      lyricGlowSelection(line, const Duration(milliseconds: 500)),
      const TextSelection(baseOffset: 0, extentOffset: 6),
    );
    expect(
      lyricGlowSelection(line, const Duration(milliseconds: 1500)),
      isNull,
    );
    expect(
      lyricGlowSelection(line, const Duration(milliseconds: 2500)),
      const TextSelection(baseOffset: 6, extentOffset: 11),
    );
    expect(lyricGlowSelection(line, const Duration(seconds: 3)), isNull);
  });

  test('untimed or unusable word data falls back to current line glow', () {
    for (final words in <List<LyricWord>?>[
      null,
      [],
      [LyricWord(text: 'different', start: Duration.zero)],
    ]) {
      final line = LyricLine(
        start: Duration.zero,
        end: const Duration(seconds: 5),
        text: 'Hello world',
        words: words,
      );
      expect(
        lyricGlowSelection(line, const Duration(seconds: 2)),
        const TextSelection(baseOffset: 0, extentOffset: 11),
      );
    }
  });
}
