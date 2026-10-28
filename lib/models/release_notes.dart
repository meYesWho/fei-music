/// The bundled update.md is the sole source for about-page notes.
class ReleaseNotes {
  const ReleaseNotes({
    required this.version,
    required this.date,
    required this.groups,
  });

  final String version;
  final String date;
  final List<ReleaseNotesGroup> groups;

  String get displayVersion {
    final parts = version.split('.');
    if (parts.length != 3) return version;
    return '${parts[0]}.${parts[1]}${parts[2] == '0' ? '' : parts[2]}';
  }

  bool matchesVersion(String current) =>
      version == current || displayVersion == current;

  static List<ReleaseNotes> parse(String markdown) {
    final releases = <ReleaseNotes>[];
    String? version;
    var date = '';
    var groups = <ReleaseNotesGroup>[];
    void finish() {
      if (version != null) {
        releases.add(
          ReleaseNotes(version: version, date: date, groups: groups),
        );
      }
    }

    for (final line in markdown.split('\n')) {
      final heading = RegExp(
        r'^## v([^\s]+)(?:\s*·\s*(.+))?$',
      ).firstMatch(line.trim());
      if (heading != null) {
        finish();
        version = heading[1];
        date = heading[2]?.trim() ?? '';
        groups = [];
      } else if (version != null && line.startsWith('### ')) {
        groups.add(ReleaseNotesGroup(line.substring(4).trim(), []));
      } else if (version != null && line.trimLeft().startsWith('- ')) {
        if (groups.isEmpty) groups.add(ReleaseNotesGroup('版本变化', []));
        groups.last.items.add(line.trimLeft().substring(2).replaceAll('`', ''));
      }
    }
    finish();
    return releases;
  }
}

class ReleaseNotesGroup {
  const ReleaseNotesGroup(this.title, this.items);
  final String title;
  final List<String> items;
}
