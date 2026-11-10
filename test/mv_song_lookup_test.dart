import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/mv_service.dart';

http.Response response(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
Map<String, dynamic> result(
  String hash,
  String title,
  String artist, {
  String mv = 'MV',
}) => {
  'FileHash': hash,
  'OriSongName': title,
  'SingerName': artist,
  'mvdata': [
    {'id': '12', 'hash': mv},
  ],
};
const song = Song(id: 'song', title: '晴天', artist: '周杰伦', hash: 'AUDIO');

void main() {
  test(
    'search MV metadata survives a cache round trip and ignores empty references',
    () {
      final parsed = Song.fromSearch({
        ...result('AUDIO', '晴天', '周杰伦'),
        'mvdata': [
          {'id': '0', 'hash': ''},
          {'id': 117613, 'hash': 'VIDEO'},
        ],
      });
      expect(parsed.mvId, '117613');
      expect(parsed.mvHash, 'VIDEO');
      final restored = Song.fromCache(parsed.toCache());
      expect(restored.mvId, parsed.mvId);
      expect(restored.mvHash, parsed.mvHash);
      expect(Song.fromCache(song.toCache()).mvId, isNull);
    },
  );

  test('Kugou factories retain the observed mvdata shape when present', () {
    final json = <String, dynamic>{
      'mvdata': [
        {'id': '7', 'hash': 'VIDEO'},
      ],
    };
    for (final factory in <Song Function(Map<String, dynamic>)>[
      Song.fromSearch,
      Song.fromTopSong,
      Song.fromTopCard,
      Song.fromDaily,
      Song.fromPersonalFm,
      Song.fromPlaylist,
      Song.fromArtistAudio,
      Song.fromFm,
      Song.fromAlbum,
    ]) {
      final song = factory(json);
      expect(song.mvId, '7');
      expect(song.mvHash, 'VIDEO');
    }
  });

  test('successful lookup is cached for repeat menu opens', () async {
    var requests = 0;
    final service = MvService(
      ApiClient(
        client: MockClient((_) async {
          requests++;
          return response([result('AUDIO', '晴天', '周杰伦')]);
        }),
      ),
    );
    expect(await service.forSong(song), isNotNull);
    expect(await service.forSong(song), isNotNull);
    expect(requests, 1);
  });

  test('a malformed response is not cached as no MV', () async {
    var requests = 0;
    final service = MvService(
      ApiClient(
        client: MockClient((_) async {
          requests++;
          return response(requests == 1 ? {'message': 'unavailable'} : []);
        }),
      ),
    );
    await expectLater(service.forSong(song), throwsA(isA<ApiException>()));
    expect(await service.forSong(song), isNull);
    expect(requests, 2);
  });

  test('explicit MV metadata avoids a search', () async {
    final service = MvService(
      ApiClient(
        client: MockClient((_) async => throw StateError('must not request')),
      ),
    );
    final mv = await service.forSong(
      const Song(
        id: '1',
        title: '晴天',
        artist: '周杰伦',
        hash: 'AUDIO',
        mvId: '117613',
        mvHash: 'VIDEO',
      ),
    );
    expect(mv?.hash, 'VIDEO');
  });

  test(
    'prioritizes exact audio hash over a different artist with the same title',
    () async {
      final service = MvService(
        ApiClient(
          client: MockClient(
            (_) async => response([
              result('OTHER', '晴天', '蓝心羽', mv: 'WRONG'),
              result('audio', '晴天', '周杰伦', mv: 'RIGHT'),
            ]),
          ),
        ),
      );
      expect((await service.forSong(song))?.hash, 'RIGHT');
    },
  );

  test(
    'matches normalized title AND artist but preserves live version distinctions',
    () async {
      final service = MvService(
        ApiClient(
          client: MockClient(
            (_) async => response([
              result('OTHER', '晴天 (Live)', '周杰伦', mv: 'LIVE'),
              result('OTHER2', ' 晴 天 ', ' 周杰伦 ', mv: 'RIGHT'),
            ]),
          ),
        ),
      );
      expect((await service.forSong(song))?.hash, 'RIGHT');
    },
  );

  test(
    'does not borrow MV from another version when exact audio has no MV',
    () async {
      final service = MvService(
        ApiClient(
          client: MockClient(
            (_) async => response([
              result('OTHER', '晴天', '周杰伦'),
              {
                'FileHash': 'AUDIO',
                'OriSongName': '晴天',
                'SingerName': '周杰伦',
                'mvdata': [],
              },
            ]),
          ),
        ),
      );
      expect(await service.forSong(song), isNull);
    },
  );

  test('caches a confirmed absence and coalesces in-flight lookups', () async {
    var requests = 0;
    final gate = Completer<void>();
    final service = MvService(
      ApiClient(
        client: MockClient((_) async {
          requests++;
          await gate.future;
          return response([result('OTHER', '晴天', '其他歌手')]);
        }),
      ),
    );
    final first = service.forSong(song);
    final second = service.forSong(song);
    gate.complete();
    expect(await first, isNull);
    expect(await second, isNull);
    expect(await service.forSong(song), isNull);
    expect(requests, 1);
  });

  test('failed lookup can be retried without poisoning the cache', () async {
    var requests = 0;
    final service = MvService(
      ApiClient(
        client: MockClient((_) async {
          requests++;
          if (requests == 1) return http.Response('unavailable', 403);
          return response([result('AUDIO', '晴天', '周杰伦')]);
        }),
      ),
    );
    await expectLater(service.forSong(song), throwsA(isA<ApiException>()));
    expect(await service.forSong(song), isNotNull);
    expect(requests, 2);
  });

  test('local and NetEase songs do not borrow MV from Kugou', () async {
    final service = MvService(
      ApiClient(
        client: MockClient((_) async => throw StateError('must not request')),
      ),
    );
    for (final source in [SongSource.local, SongSource.netease]) {
      expect(
        await service.forSong(
          Song(
            id: '1',
            title: '晴天',
            artist: '周杰伦',
            hash: 'AUDIO',
            source: source,
          ),
        ),
        isNull,
      );
    }
  });
}
