import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kgka_music_hl/controllers/auth_controller.dart';
import 'package:kgka_music_hl/core/api_client.dart';
import 'package:kgka_music_hl/models/music_models.dart';
import 'package:kgka_music_hl/services/cache_service.dart';
import 'package:kgka_music_hl/services/music_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StartupApi extends MusicApi {
  StartupApi() : super(ApiClient());

  final refresh = Completer<LoginSession>();
  Completer<UserProfile>? delayedProfile;
  LoginSession? activeSession;
  int profileRequests = 0;

  @override
  void setSession(LoginSession? session) => activeSession = session;

  @override
  Future<LoginSession> refreshToken({LoginSession? current}) => refresh.future;

  @override
  Future<UserProfile> userDetail() async {
    profileRequests++;
    return delayedProfile?.future ?? const UserProfile(nickname: 'Fresh');
  }

  @override
  Future<UserVipInfo> vipDetail() async => UserVipInfo.fromJson({});

  @override
  Future<List<PlaylistSummary>> userPlaylists({
    int page = 1,
    int pageSize = 30,
  }) async => [];

  @override
  Future<void> logout() async {}
}

const refreshedSession = LoginSession(
  userId: 'first',
  token: 'fresh',
  t1: 't1',
);
const newSession = LoginSession(userId: 'second', token: 'new', t1: 't1');

Future<void> flushAsync() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StartupApi api;
  late AuthController auth;
  late CacheService cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'ka_music_token': 'stored',
      'ka_music_t1': 'stored-t1',
      'ka_music_session_id': 'stored-session',
      'ka_music_user_id': 'first',
      'settings.auto_claim_vip_enabled': false,
    });
    cache = CacheService();
    await cache.write(
      'cache_user_first',
      const UserProfile(nickname: 'Cached').toCache(),
    );
    api = StartupApi();
    auth = AuthController(api, cache);
  });

  var disposed = false;
  tearDown(() {
    if (!disposed) auth.dispose();
    disposed = false;
  });

  test(
    'cached session is ready while token refresh is still pending',
    () async {
      var restored = false;
      final restoring = auth.restore().then((_) => restored = true);
      await flushAsync();

      expect(api.refresh.isCompleted, isFalse);
      expect(auth.isRestoring, isFalse);
      expect(auth.profile?.nickname, 'Cached');
      expect(restored, isTrue);
      expect(api.profileRequests, 0);

      api.refresh.complete(refreshedSession);
      await restoring;
      await flushAsync();
      expect(auth.session?.token, 'fresh');
      expect(auth.profile?.nickname, 'Fresh');
    },
  );

  test('mismatched refreshed account invalidates restored session', () async {
    unawaited(auth.restore());
    await flushAsync();
    api.refresh.complete(newSession);
    await flushAsync();
    expect(auth.isLoggedIn, isFalse);
    expect(auth.profile, isNull);
    expect(
      (await SharedPreferences.getInstance()).getString('ka_music_session_id'),
      isNull,
    );
    expect(api.activeSession, isNull);
    expect(
      (await SharedPreferences.getInstance()).getString('ka_music_token'),
      isNull,
    );
  });

  test('late token refresh cannot overwrite a newer login', () async {
    unawaited(auth.restore());
    await flushAsync();
    await auth.loginWithSession(newSession);
    api.refresh.complete(refreshedSession);
    await flushAsync();
    expect(auth.session?.userId, 'second');
    expect(api.activeSession?.token, 'new');
    expect(
      (await SharedPreferences.getInstance()).getString('ka_music_token'),
      'new',
    );
  });

  test('late token refresh cannot revive a logged out session', () async {
    unawaited(auth.restore());
    await flushAsync();
    await auth.logout();
    api.refresh.complete(refreshedSession);
    await flushAsync();
    expect(auth.isLoggedIn, isFalse);
    expect(api.activeSession, isNull);
    expect(
      (await SharedPreferences.getInstance()).getString('ka_music_token'),
      isNull,
    );
  });

  test('late profile response cannot repopulate logged out account', () async {
    unawaited(auth.restore());
    await flushAsync();
    api.delayedProfile = Completer<UserProfile>();
    api.refresh.complete(refreshedSession);
    await flushAsync();
    await auth.logout();
    api.delayedProfile!.complete(const UserProfile(nickname: 'Stale'));
    await flushAsync();
    expect(auth.profile, isNull);
    expect(auth.playlists, isEmpty);
    expect(
      (await cache.read('cache_user_first', decode: UserProfile.fromCache)),
      isNull,
    );
  });

  test('token refresh completion is ignored after disposal', () async {
    unawaited(auth.restore());
    await flushAsync();
    auth.dispose();
    disposed = true;
    api.refresh.complete(refreshedSession);
    await flushAsync();
    expect(auth.session?.token, 'stored');
    expect(api.profileRequests, 0);
    expect(
      (await SharedPreferences.getInstance()).getString('ka_music_token'),
      'stored',
    );
  });

  test(
    'failed background refresh leaves cached profile available offline',
    () async {
      unawaited(auth.restore());
      await flushAsync();
      api.delayedProfile = Completer<UserProfile>();
      api.refresh.completeError(StateError('offline'));
      await flushAsync();
      expect(auth.isRestoring, isFalse);
      expect(auth.session?.token, 'stored');
      expect(auth.profile?.nickname, 'Cached');
      api.delayedProfile!.completeError(StateError('offline'));
      await flushAsync();
      expect(auth.profile?.nickname, 'Cached');
    },
  );
}
