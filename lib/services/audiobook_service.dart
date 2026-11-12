import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/music_models.dart';
import 'kugou_audiobook_client.dart';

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
    id: asString(json['album_id'] ?? json['id'] ?? json['albumid']) ?? '',
    title:
        asString(json['album_name'] ?? json['name'] ?? json['title']) ??
        '未命名有声书',
    author: asString(json['author_name'] ?? json['author'] ?? json['singer']),
    coverUrl: normalizeImageUrl(
      asString(
        json['sizable_cover'] ?? json['img'] ?? json['imgurl'] ?? json['cover'],
      ),
    ),
    intro: asString(json['intro'] ?? json['mix_intro'] ?? json['full_intro']),
    chapterCount: asInt(
      json['audio_total'] ??
          json['audio_count'] ??
          json['audiocount'] ??
          json['songcount'],
    ),
    isPaid: asInt(json['is_pay']) == 1,
  );
}

class AudiobookTag {
  const AudiobookTag({required this.id, required this.name});
  final int id;
  final String name;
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

/// Signed longaudio requests share transport with music, but never its session.
/// Free chapters use the reference tracker protocol; music playback stays separate.
class AudiobookService {
  AudiobookService(this._client) : _gateway = KugouAudiobookClient(_client);
  final ApiClient _client;
  final KugouAudiobookClient _gateway;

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
    final json = await _gateway.request(
      '/longaudio/v2/album_audios',
      method: 'POST',
      router: 'openapi.kugou.com',
      scene: '78',
      body: {
        'album_id': book.id,
        'area_code': 1,
        'tagid': 0,
        'page': page,
        'pagesize': pageSize,
      },
    );
    final raw = json['data'];
    final data = asMap(raw);
    final items = raw is List
        ? raw
        : asList(data['audios'] ?? data['list'] ?? data['audio_list']);
    final total = asInt(json['total'] ?? data['total']) ?? book.chapterCount;
    final songs = items
        .whereType<Map>()
        .where(
          (item) =>
              (asInt(item['fail_process_128']) ?? 0) == 0 &&
              (asInt(item['fail_process']) ?? 0) == 0,
        )
        .map((item) {
          final chapter = Song.fromArtistAudio(asMap(item));
          return Song(
            id: chapter.id,
            isLongAudio: true,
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

  /// Reference /song/url protocol, isolated from the proxy's device challenge.
  /// This anonymous resolver only serves chapters allowed by the upstream.
  Future<PlayUrl> playUrl(Song song) async {
    final hash = song.hash.toLowerCase();
    final key = md5
        .convert(utf8.encode('${hash}185672dd44712f60bb1736df5a377e823116-0'))
        .toString();
    final result = await _gateway.request(
      '/v5/url',
      standard: false,
      router: 'trackercdn.kugou.com',
      parameters: {
        'album_id': song.albumId ?? '0',
        'area_code': 1,
        'hash': hash,
        'ssa_flag': 'is_fromtrack',
        'version': 11430,
        'page_id': 967177915,
        'quality': '128',
        'album_audio_id': song.albumAudioId ?? '0',
        'behavior': 'play',
        'pid': 411,
        'cmd': 26,
        'pidversion': 3001,
        'IsFreePart': 0,
        'ppage_id': '356753938,823673182,967485191',
        'cdnBackup': 1,
        'module': '',
        'clientver': 11430,
        'key': key,
      },
    );
    return PlayUrl.fromJson(result);
  }

  Future<List<Audiobook>> homeSection(String section) async {
    final (path, method, params, body) = switch (section) {
      'daily' => (
        '/longaudio/v1/home_new/daily_recommend',
        'POST',
        <String, Object?>{'module_id': 1, 'size': 30, 'page': 1},
        null,
      ),
      'rank' => (
        '/longaudio/v1/home_new/rank_card_recommend',
        'GET',
        <String, Object?>{'platform': 'ios'},
        null,
      ),
      'week' => (
        '/longaudio/v1/home_new/week_new_albums_recommend',
        'POST',
        <String, Object?>{'clientver': 12329},
        <String, Object?>{'album_playlist': []},
      ),
      'vip' => (
        '/longaudio/v1/home_new/vip_select_recommend',
        'POST',
        <String, Object?>{'position': '2', 'clientver': 12329},
        <String, Object?>{'album_playlist': []},
      ),
      _ => throw ArgumentError.value(section, 'section'),
    };
    final result = await _gateway.request(
      path,
      method: method,
      parameters: params,
      body: body,
      standard: false,
    );
    final data = result['data'];
    final items = <dynamic>[];
    if (section == 'rank' && data is List) {
      for (final group in data.whereType<Map>()) {
        items.addAll(asList(group['albums']));
      }
    } else if (data is List) {
      items.addAll(data);
    } else {
      final map = asMap(data);
      items.addAll(asList(map['list'] ?? map['info'] ?? map['albums']));
    }
    return _books(items);
  }

  Future<AudiobookPageData> freeLibrary({
    int tagId = 906,
    int sort = 0,
    int gender = 0,
    int status = 0,
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _gateway.request(
      '/longaudio/v1/album/list',
      parameters: {
        'api_ver': 2,
        'free': 1,
        'tag_id': tagId,
        'sort': sort,
        'gender': gender,
        'status': status,
        'page': page,
        'page_size': pageSize,
      },
    );
    final data = asMap(response['data']);
    final raw = asList(data['data_list']);
    return AudiobookPageData(
      books: _books(raw),
      hasMore: data['is_end'] != null
          ? asInt(data['is_end']) != 1
          : raw.length >= pageSize,
    );
  }

  Future<List<AudiobookTag>> tags() async {
    final result = await _gateway.request(
      '/v3/list_audiobook_tags',
      parameters: {'platform': 'android'},
      router: 'longaudio.kugou.com',
    );
    final roots = asList(result['data']).whereType<Map>();
    final root =
        roots.where((item) => asInt(item['tag_id']) == 906).firstOrNull ??
        roots.firstOrNull;
    final seen = <int>{};
    return asList(root?['son'])
        .whereType<Map>()
        .map(
          (item) => AudiobookTag(
            id: asInt(item['tag_id']) ?? 0,
            name: asString(item['tag_name']) ?? '',
          ),
        )
        .where((tag) => tag.id > 0 && tag.name.isNotEmpty && seen.add(tag.id))
        .toList();
  }

  Future<AudiobookPageData> search(
    String keyword, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (keyword.trim().isEmpty) {
      return const AudiobookPageData(books: [], hasMore: false);
    }
    final result = await _gateway.request(
      '/complexsearch/v4/search/song',
      parameters: {
        'area_code': 1,
        'albumhide': 1,
        'com_user_type': 0,
        'privilegefilter': 0,
        'dopicfull': 1,
        'filter': 12,
        'platform': 'AndroidFilter',
        'tag': 'em',
        'recver': 2,
        'iscorrection': 1,
        'search_ability': 223,
        'sec_aggre': 1,
        'sec_aggre_bitmap': 0,
        'mode_ability': 1,
        'nocollect': 1,
        'user_type': 0,
        'keyword': keyword.trim(),
        'page': page,
        'pagesize': pageSize,
      },
    );
    final data = asMap(result['data']);
    final raw = asList(data['lists']);
    final items = raw
        .whereType<Map>()
        .map(
          (item) => <String, dynamic>{
            'album_id': item['AlbumID'],
            'album_name': _plain(item['AlbumName']),
            'author_name': _plain(item['SingerName']),
            'sizable_cover':
                asMap(item['trans_param'])['union_cover'] ?? item['Image'],
          },
        )
        .toList();
    final total = asInt(data['total']);
    return AudiobookPageData(
      books: _books(items),
      hasMore:
          raw.length >= pageSize && (total == null || page * pageSize < total),
    );
  }

  Future<Audiobook> detail(Audiobook book) async {
    final result = await _gateway.request(
      '/openapi/v2/broadcast',
      method: 'POST',
      scene: '78',
      standard: false,
      body: {
        'data': [
          {'album_id': book.id},
        ],
        'show_album_tag': 1,
        'fields':
            'album_name,album_id,category,authors,sizable_cover,intro,author_name,trans_param,album_tag,mix_intro,full_intro,is_publish',
      },
    );
    final data = result['data'];
    final raw = data is List ? data.firstOrNull : data;
    if (raw is! Map) return book;
    final detail = Audiobook.fromJson(asMap(raw));
    return Audiobook(
      id: book.id,
      title: detail.title == '未命名有声书' ? book.title : detail.title,
      author: detail.author ?? book.author,
      coverUrl: detail.coverUrl ?? book.coverUrl,
      intro: detail.intro?.trim().isNotEmpty == true
          ? detail.intro
          : book.intro,
      chapterCount: detail.chapterCount ?? book.chapterCount,
      isPaid: detail.isPaid || book.isPaid,
    );
  }

  List<Audiobook> _books(List<dynamic> raw) {
    final seen = <String>{};
    return raw
        .whereType<Map>()
        .map((item) => Audiobook.fromJson(asMap(item)))
        .where(
          (book) => book.id.isNotEmpty && book.id != '0' && seen.add(book.id),
        )
        .toList();
  }

  String _plain(Object? value) =>
      (asString(value) ?? '').replaceAll(RegExp(r'<[^>]*>'), '');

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

  /// Keep pagination with the playback snapshot so restarting needs no replay
  /// of every earlier page before the next chapter can load.
  Map<String, dynamic> toSnapshot() => {
    'book': {
      'album_id': book.id,
      'album_name': book.title,
      'author_name': book.author,
      'cover': book.coverUrl,
      'intro': book.intro,
      'audio_total': book.chapterCount,
      'is_pay': book.isPaid ? 1 : 0,
    },
    'songs': songs.map((song) => song.toCache()).toList(),
    'page': _page,
    'hasMore': hasMore,
    'total': total,
  };

  factory AudiobookPlaybackSession.fromSnapshot(
    AudiobookService service,
    Map<String, dynamic> data,
  ) {
    final book = Audiobook.fromJson(asMap(data['book']));
    final page = data['page'];
    if (book.id.isEmpty ||
        page is! int ||
        page < 0 ||
        data['hasMore'] is! bool ||
        data['songs'] is! List) {
      throw const FormatException('Invalid audiobook session');
    }
    final session = AudiobookPlaybackSession(service, book);
    session.songs.addAll(
      (data['songs'] as List)
          .whereType<Map<String, dynamic>>()
          .map(Song.fromCache)
          .where((song) => song.hash.isNotEmpty),
    );
    session._page = page;
    session.hasMore = data['hasMore'] as bool;
    session.total = asInt(data['total']);
    return session;
  }

  final AudiobookService service;
  final Audiobook book;
  final songs = <Song>[];
  int _page = 0;
  int? total;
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
      total = result.total;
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
