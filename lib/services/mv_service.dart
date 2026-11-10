import '../core/api_client.dart';
import '../models/music_models.dart';

class MusicVideo {
  const MusicVideo({
    required this.id,
    required this.hash,
    required this.title,
    required this.artist,
    this.coverUrl,
  });

  final String id;
  final String hash;
  final String title;
  final String artist;
  final String? coverUrl;
  String get key => id.isNotEmpty ? id : hash.toLowerCase();
}

class MusicVideoPage {
  const MusicVideoPage(this.items, {required this.hasMore});
  final List<MusicVideo> items;
  final bool hasMore;
}

/// Uses MV references included in song search. Artist/video-list endpoints on
/// the current backend are unavailable, so they are deliberately not used.
class MvService {
  MvService(this._client);
  final ApiClient _client;

  final _songCache = <String, MusicVideo?>{};
  final _pendingSongs = <String, Future<MusicVideo?>>{};

  /// Returns a song's own MV, never the first vaguely related search result.
  Future<MusicVideo?> forSong(Song song) {
    if (song.source != SongSource.kugou) return Future.value(null);
    final direct = _reference(song);
    if (direct != null) return Future.value(direct);
    final key = [
      song.source.name,
      song.hash.toLowerCase(),
      song.title,
      song.artist,
    ].join('\u0000');
    if (_songCache.containsKey(key)) return Future.value(_songCache[key]);
    return _pendingSongs.putIfAbsent(key, () async {
      try {
        final video = await _lookupSong(song);
        // Bound memory for long-running car sessions.
        if (_songCache.length >= 300) _songCache.remove(_songCache.keys.first);
        _songCache[key] = video;
        return video;
      } finally {
        _pendingSongs.remove(key);
      }
    });
  }

  Future<MusicVideo?> _lookupSong(Song song) async {
    final title = _normalize(song.title);
    final artist = _normalize(song.artist);
    if (title.isEmpty ||
        artist.isEmpty ||
        title == '未知歌曲' ||
        artist == '未知艺人') {
      return null;
    }
    final raw = await _client.get('/search', {
      'keywords': '${song.title} ${song.artist}',
      'type': 'song',
      'page': 1,
      'pagesize': 30,
    });
    final json = asMap(raw);
    _checkStatus(json);
    final payload = raw is List
        ? raw
        : json['songs'] ?? json['song'] ?? json['lists'];
    if (payload is! List) throw ApiException('MV 查询暂时不可用，请稍后重试');
    final candidates = payload
        .whereType<Map>()
        .map((item) => Song.fromSearch(asMap(item)))
        .toList();
    final exact = candidates
        .where(
          (candidate) =>
              song.hash.isNotEmpty &&
              candidate.hash.toLowerCase() == song.hash.toLowerCase(),
        )
        .toList();
    // An exact audio match with no reference is a confirmed absence; don't
    // borrow another recording's video just because the text looks similar.
    if (exact.isNotEmpty) {
      for (final candidate in exact) {
        final mv = _reference(candidate);
        if (mv != null) return mv;
      }
      return null;
    }
    for (final candidate in candidates) {
      if (_normalize(candidate.title) == title &&
          _normalize(candidate.artist) == artist) {
        final mv = _reference(candidate);
        if (mv != null) return mv;
      }
    }
    return null;
  }

  MusicVideo? _reference(Song song) {
    final id = song.mvId?.trim() ?? '';
    final hash = song.mvHash?.trim() ?? '';
    if ((id.isEmpty || id == '0') && (hash.isEmpty || hash == '0')) return null;
    return MusicVideo(
      id: id == '0' ? '' : id,
      hash: hash == '0' ? '' : hash,
      title: song.title,
      artist: song.artist,
      coverUrl: song.coverUrl,
    );
  }

  // Preserve version suffixes such as Live/remix, and punctuation inside names.
  String _normalize(String value) => value
      .toLowerCase()
      .trim()
      .replaceAll('（', '(')
      .replaceAll('）', ')')
      .replaceAll(RegExp(r'\s+'), '');

  /// A small editorial selection from existing search, not a recommendation API.
  Future<List<MusicVideo>> featured() async {
    final batches = await Future.wait([
      for (final keyword in ['周杰伦', '邓紫棋', '林俊杰'])
        search(keyword).then<List<MusicVideo>?>(
          (page) => page.items,
          onError: (Object _) => null,
        ),
    ]);
    if (batches.every((batch) => batch == null)) {
      throw ApiException('暂时无法加载精选 MV，请重试');
    }
    final selected = <MusicVideo>[];
    final seen = <String>{};
    for (var index = 0; index < 3; index++) {
      for (final batch in batches) {
        if (batch == null || index >= batch.length) continue;
        final video = batch[index];
        if (seen.add(video.key)) selected.add(video);
        if (selected.length == 6) break;
      }
      if (selected.length == 6) break;
    }
    return Future.wait(selected.map(_withVideoCover));
  }

  Future<MusicVideo> _withVideoCover(MusicVideo video) async {
    if (video.id.isEmpty) return video;
    try {
      final raw = await _client.get('/video/detail', {'id': video.id});
      final details = asList(
        raw is List ? raw : asMap(raw)['data'],
      ).whereType<Map>();
      if (details.isEmpty) return video;
      final detail = asMap(details.first);
      return MusicVideo(
        id: video.id,
        hash: video.hash,
        title: asString(detail['video_name']) ?? video.title,
        artist: asString(detail['author_name']) ?? video.artist,
        coverUrl:
            normalizeImageUrl(
              asString(detail['hdpic']) ?? asString(detail['cover']),
            ) ??
            video.coverUrl,
      );
    } catch (_) {
      // A failed thumbnail request must not hide an otherwise playable MV.
      return video;
    }
  }

  Future<MusicVideoPage> search(String keywords, {int page = 1}) async {
    const pageSize = 30;
    final raw = await _client.get('/search', {
      'keywords': keywords.trim(),
      'type': 'song',
      'page': page,
      'pagesize': pageSize,
    });
    final json = asMap(raw);
    _checkStatus(json);
    final songs = raw is List
        ? raw
        : asList(json['songs'] ?? json['song'] ?? json['lists']);
    final videos = <String, MusicVideo>{};
    for (final item in songs.whereType<Map>()) {
      final song = asMap(item);
      for (final reference in asList(song['mvdata']).whereType<Map>()) {
        final mv = asMap(reference);
        final id = asString(mv['id']) ?? '';
        final hash = asString(mv['hash']) ?? '';
        if ((id.isEmpty || id == '0') && hash.isEmpty) continue;
        final video = MusicVideo(
          id: id == '0' ? '' : id,
          hash: hash,
          title:
              asString(song['OriSongName']) ??
              asString(song['FileName']) ??
              'MV',
          artist: asString(song['SingerName']) ?? '',
          coverUrl: normalizeImageUrl(asString(song['Image'])),
        );
        videos.putIfAbsent(video.key, () => video);
      }
    }
    return MusicVideoPage(
      videos.values.toList(),
      hasMore: songs.length >= pageSize,
    );
  }

  Future<Uri> playbackUri(MusicVideo video) async {
    var hash = video.hash;
    if (hash.isEmpty && video.id.isNotEmpty) {
      final raw = await _client.get('/video/detail', {'id': video.id});
      final detail = asMap(raw);
      _checkStatus(detail);
      final details = asList(
        raw is List ? raw : detail['data'],
      ).whereType<Map>();
      if (details.isNotEmpty) {
        final item = asMap(details.first);
        for (final key in [
          'hd_hash',
          'qhd_hash',
          'sd_hash',
          'ld_hash',
          'fhd_hash',
        ]) {
          final candidate = asString(item[key]);
          if (candidate != null && candidate.isNotEmpty) {
            hash = candidate;
            break;
          }
        }
      }
    }
    if (hash.isEmpty) throw ApiException('这个 MV 暂时没有可播放版本');
    final response = asMap(await _client.get('/video/url', {'hash': hash}));
    _checkStatus(response);
    final data = asMap(response['data'] ?? response);
    final urls = asMap(data[hash.toLowerCase()] ?? data[hash]);
    for (final candidate in [
      urls['downurl'],
      ...asList(urls['backupdownurl']),
    ]) {
      final text = asString(candidate);
      if (text == null) continue;
      final uri = Uri.tryParse(text);
      if (uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty) {
        return uri;
      }
    }
    throw ApiException('这个 MV 暂时无法播放，请稍后重试');
  }

  void _checkStatus(Map<String, dynamic> response) {
    if (asInt(response['status']) == 0 ||
        (asInt(response['error_code']) ?? 0) != 0) {
      throw ApiException('MV 服务暂时不可用，请稍后重试');
    }
  }
}
