import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/music_models.dart';

class Audiobook {
  const Audiobook({
    required this.id,
    required this.title,
    this.author,
    this.coverUrl,
    this.intro,
    this.chapterCount,
    this.isPaid = false,
  });

  final String id;
  final String title;
  final String? author;
  final String? coverUrl;
  final String? intro;
  final int? chapterCount;
  final bool isPaid;

  factory Audiobook.fromJson(Map<String, dynamic> json) => Audiobook(
    id: asString(json['album_id']) ?? '',
    title: asString(json['album_name']) ?? '未命名有声书',
    author: asString(json['author_name']),
    coverUrl: normalizeImageUrl(asString(json['sizable_cover'])),
    intro: asString(json['intro']),
    chapterCount: asInt(json['audio_total']),
    isPaid: asInt(json['is_pay']) == 1,
  );
}

class AudiobookPageData {
  const AudiobookPageData({required this.books, required this.hasMore});
  final List<Audiobook> books;
  final bool hasMore;
}

class AudiobookChapters {
  const AudiobookChapters({
    required this.songs,
    required this.hasMore,
    this.total,
  });
  final List<Song> songs;
  final bool hasMore;
  final int? total;
}

/// Uses the same client/session and song URL resolver as ordinary music.
/// Only the currently deployed recommendation and chapter routes are used.
class AudiobookService {
  AudiobookService(this._client);
  final ApiClient _client;

  Future<AudiobookPageData> recommendations({
    int page = 1,
    int pageSize = 20,
  }) async {
    final json = asMap(
      await _client.get('/longaudio/daily/recommend', {
        'page': page,
        'pagesize': pageSize,
      }),
    );
    _check(json);
    final raw = asList(json['albums']);
    return AudiobookPageData(
      books: raw
          .whereType<Map>()
          // Missing/unknown pricing is not evidence of a free book.
          .where((item) => asInt(item['is_pay']) == 0)
          .map((item) => Audiobook.fromJson(asMap(item)))
          .where((book) => book.id.isNotEmpty)
          .toList(),
      hasMore: json['is_end'] != null
          ? asInt(json['is_end']) != 1
          : raw.length >= pageSize,
    );
  }

  /// This endpoint explicitly labels this group as free, unlike other ranks.
  Future<List<Audiobook>> freeNovels() async {
    final raw = await _client.get('/longaudio/rank/recommend');
    final json = asMap(raw);
    _check(json);
    final groups = raw is List ? raw : json['data'];
    if (groups is! List) throw ApiException('免费小说加载失败，请重试');
    final books = <String, Audiobook>{};
    for (final value in groups.whereType<Map>()) {
      final group = asMap(value);
      if (asString(group['rank_name'])?.trim() != '免费小说') continue;
      for (final item in asList(group['albums']).whereType<Map>()) {
        final data = asMap(item);
        // An explicit paid/invalid flag overrides the group's free label.
        if (data.containsKey('is_pay') && asInt(data['is_pay']) != 0) continue;
        final book = Audiobook.fromJson(data);
        if (book.id.isNotEmpty) books.putIfAbsent(book.id, () => book);
      }
    }
    return books.values.toList();
  }

  Future<AudiobookChapters> chapters(
    Audiobook book, {
    int page = 1,
    int pageSize = 30,
  }) async {
    // ApiClient unwraps top-level data, which is a List for this route.
    // The raw sibling `total` is therefore unavailable; pagination uses the
    // requested page size and the recommendation's known chapter count.
    final raw = await _client.get('/longaudio/album/audios', {
      'album_id': book.id,
      'page': page,
      'pagesize': pageSize,
    });
    final json = asMap(raw);
    _check(json);
    final items = raw is List ? raw : asList(json['data'] ?? json['list']);
    final total = asInt(json['total']) ?? book.chapterCount;
    final songs = items
        .whereType<Map>()
        .map((item) {
          final chapter = Song.fromArtistAudio(asMap(item));
          return Song(
            id: chapter.id,
            title: chapter.title,
            artist: chapter.artist == '未知艺人'
                ? book.author ?? chapter.artist
                : chapter.artist,
            hash: chapter.hash,
            albumId: chapter.albumId ?? book.id,
            albumAudioId: chapter.albumAudioId,
            albumName: chapter.albumName ?? book.title,
            coverUrl: chapter.coverUrl ?? book.coverUrl,
            duration: chapter.duration,
            artists: chapter.artists,
            releaseDate: chapter.releaseDate,
          );
        })
        .where((song) => song.hash.isNotEmpty)
        .toList();
    return AudiobookChapters(
      songs: songs,
      total: total,
      hasMore:
          items.length >= pageSize &&
          (total == null || page * pageSize < total),
    );
  }

  void _check(Map<String, dynamic> json) {
    final code = asInt(json['error_code'] ?? json['errcode']);
    if (asInt(json['status']) == 0 || (code != null && code != 0)) {
      throw ApiException(asString(json['errmsg'] ?? json['error']) ?? '听书加载失败');
    }
  }
}

/// Shared by the chapter list and player so pagination survives closing the page.
class AudiobookPlaybackSession extends ChangeNotifier {
  AudiobookPlaybackSession(this.service, this.book);

  final AudiobookService service;
  final Audiobook book;
  final songs = <Song>[];
  int _page = 0;
  bool hasMore = true;
  bool loading = false;
  String? error;
  Future<void>? _pending;

  Future<void> loadMore() {
    if (_pending != null) return _pending!;
    if (!hasMore) return Future.value();
    return _pending = _load().whenComplete(() => _pending = null);
  }

  Future<void> _load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await service.chapters(book, page: _page + 1);
      final hashes = songs.map((song) => song.hash).toSet();
      songs.addAll(result.songs.where((song) => hashes.add(song.hash)));
      _page++;
      hasMore = result.hasMore;
    } catch (_) {
      error = '章节加载失败，请重试';
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}
