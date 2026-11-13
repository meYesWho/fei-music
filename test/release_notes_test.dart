import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/config/app_config.dart';
import 'package:kgka_music_hl/models/release_notes.dart';

void main() {
  test(
    'bundled notes identify the current release and preserve all bullets',
    () {
      final markdown = File('update.md').readAsStringSync();
      final releases = ReleaseNotes.parse(markdown);
      expect(
        releases.where((r) => r.matchesVersion(AppConfig.appVersion)),
        hasLength(1),
      );
      final bullets = markdown
          .split('\n')
          .where((line) => line.trimLeft().startsWith('- '))
          .length;
      expect(
        releases.expand((r) => r.groups).expand((g) => g.items).length,
        bullets,
      );
      expect(releases.first.version, '9.3.2');
      expect(releases.first.date, '2026-11-13');
    },
  );

  test('display version keeps the standard three-part format', () {
    ReleaseNotes note(String version) =>
        ReleaseNotes(version: version, date: '', groups: []);
    expect(note('9.0.6').displayVersion, '9.0.6');
    expect(note('3.2.0').displayVersion, '3.2.0');
    expect(note('10.1.2').displayVersion, '10.1.2');
    expect(note('9.1.1').matchesVersion('9.11.0'), isFalse);
    expect(note('9.0.6').matchesVersion('9.0.6'), isTrue);
  });
}
