import 'music_models.dart';

/// 榜单接口的前三首只用于预览，不把缺少播放 hash 的预览当作歌曲队列。
class RankPreview {
  const RankPreview({required this.title, required this.artist, this.coverUrl});

  final String title;
  final String artist;
  final String? coverUrl;

  factory RankPreview.fromJson(Map<String, dynamic> json) => RankPreview(
    title: asString(json['name']) ?? '未知歌曲',
    artist: asString(json['author']) ?? '未知艺人',
    coverUrl: normalizeImageUrl(
      asString(asMap(json['trans_param'])['union_cover']),
    ),
  );

  Map<String, dynamic> toJson() => {
    'name': title,
    'author': artist,
    'trans_param': {'union_cover': coverUrl},
  };
}

class MusicRank {
  const MusicRank({
    required this.id,
    required this.name,
    this.coverUrl,
    this.preview = const [],
  });

  final String id;
  final String name;
  final String? coverUrl;
  final List<RankPreview> preview;

  String? get displayCover =>
      preview.isNotEmpty ? preview.first.coverUrl ?? coverUrl : coverUrl;

  factory MusicRank.fromJson(Map<String, dynamic> json) => MusicRank(
    id: asString(json['rankid']) ?? '',
    name: asString(json['rankname']) ?? '排行榜',
    coverUrl: normalizeImageUrl(asString(json['img_9'])),
    preview: asList(json['songinfo'])
        .whereType<Map<String, dynamic>>()
        .take(3)
        .map(RankPreview.fromJson)
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'rankid': id,
    'rankname': name,
    'img_9': coverUrl,
    'songinfo': preview.map((song) => song.toJson()).toList(),
  };
}

Song songFromRankJson(Map<String, dynamic> json) {
  final audio = asMap(json['audio_info']);
  final album = asMap(json['album_info']);
  final legacy = asMap(json['deprecated']);
  final artists = parseArtists(
    json,
    fallbackName: asString(json['author_name']),
  );
  final artist = artists.map((item) => item.name).join(' / ');
  final hash = [audio['hash_128'], legacy['hash'], json['hash']]
      .map(asString)
      .whereType<String>()
      .where((value) => value.isNotEmpty)
      .firstOrNull;
  return Song(
    id:
        asString(json['album_audio_id']) ??
        asString(json['audio_id']) ??
        hash ??
        '',
    title: stripArtistNamePrefix(asString(json['songname']) ?? '未知歌曲', artist),
    artist: artist.isEmpty ? '未知艺人' : artist,
    hash: hash ?? '',
    albumId: asString(json['album_id']),
    albumAudioId:
        asString(json['album_audio_id']) ?? asString(json['audio_id']),
    albumName: asString(album['album_name']),
    coverUrl: normalizeImageUrl(
      asString(album['sizable_cover']) ??
          asString(asMap(json['trans_param'])['union_cover']),
    ),
    artists: artists,
    duration: durationFromMilliseconds(
      audio['duration_128'] ?? legacy['duration'],
    ),
    releaseDate: releaseDateFromSongJson(json),
  );
}
