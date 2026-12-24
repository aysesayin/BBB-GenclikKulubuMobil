import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/profile_picture.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_profile_picture_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_picture_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `METHOD path` → (durum, gövde) sırası; sorgu, başlık ve gövde baytları saklanır.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);
  final Map<String, List<(int, Object?)>> routes;
  final calls = <String>[];
  final queries = <Map<String, dynamic>>[];
  final headers = <Map<String, dynamic>>[];
  final bodies = <List<int>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    queries.add(o.uri.queryParameters);
    headers.add(o.headers);
    bodies.add(body == null ? const [] : [for (final chunk in await body.toList()) ...chunk]);
    final queue = routes[key];
    final (status, json) = queue == null || queue.isEmpty ? (404, null) : (queue.length > 1 ? queue.removeAt(0) : queue.first);
    return ResponseBody.fromString(
      json == null ? '' : jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _profile = 'GET /api/v1/profil';
const _root = '/api/v1/auth/bursa-hesap/profil/gorsel';

const _avatarJson = {
  'id': 'a1',
  'ad': 'Tilki',
  'adres': 'https://hesap.bursa.bel.tr/api/v1/avatarlar/a1.webp',
};

Map<String, Object?> _dto({String durum = 'acik', String? tur = 'avatar', String? adres, String? avatarId = 'a1', bool foto = true}) => {
  'durum': durum,
  'tur': tur,
  'adres': adres ?? 'https://hesap.bursa.bel.tr/api/v1/avatarlar/a1.webp',
  'avatarId': avatarId,
  'fotografYuklenebilir': foto,
  'avatarlar': [_avatarJson],
};

Future<(LiveProfilePictureService, _Adapter)> _service(Map<String, List<(int, Object?)>> routes, {List<String>? tokens}) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter({
    _profile: [(200, <String, Object?>{})],
    ...routes,
  });
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  final client = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  final queue = [...?tokens];
  return (
    LiveProfilePictureService(
      client,
      refreshToken: () async => queue.isEmpty ? 'rt-1' : (queue.length > 1 ? queue.removeAt(0) : queue.first),
      readFile: (path) async => Uint8List.fromList([0xFF, 0xD8, 0xFF, ...utf8.encode(path)]),
    ),
    adapter,
  );
}

void main() {
  group('eşleyici', () {
    test('sözleşme örneği: acik, avatar, https adresler', () {
      final p = ProfilePictureMappers.picture(_dto());
      expect(p.status, ProfilePictureStatus.open);
      expect(p.kind, ProfilePictureKind.avatar);
      expect(p.url, 'https://hesap.bursa.bel.tr/api/v1/avatarlar/a1.webp');
      expect(p.avatarId, 'a1');
      expect(p.photoUploadable, isTrue);
      expect(p.avatars.single, const ProfileAvatarOption(id: 'a1', name: 'Tilki', url: 'https://hesap.bursa.bel.tr/api/v1/avatarlar/a1.webp'));
      expect(p.removable, isTrue);
      expect(p.changeable, isTrue);
    });

    test('her durum: yenidenBaglan düğmeyi çizer, yakinda / veliGerekli / bilinmeyen çizmez', () {
      ProfilePicture of(String durum) => ProfilePictureMappers.picture({
        'durum': durum,
        'tur': null,
        'adres': null,
        'avatarId': null,
        'fotografYuklenebilir': false,
        'avatarlar': <Object>[],
      });
      expect(of('yenidenBaglan').status, ProfilePictureStatus.reconnect);
      expect(of('yenidenBaglan').changeable, isTrue);
      expect(of('yakinda').status, ProfilePictureStatus.comingSoon);
      expect(of('yakinda').changeable, isFalse);
      expect(of('veliGerekli').status, ProfilePictureStatus.parentRequired);
      expect(of('veliGerekli').changeable, isFalse);
      expect(of('yeniDurum').status, ProfilePictureStatus.comingSoon, reason: 'bilinmeyen değer yakinda sayılır');
      expect(of('acik').changeable, isFalse, reason: 'açık ama yapılacak iş yok');
    });

    test('https olmayan adres baş harflere düşer; kimliksiz avatar atlanır; açık değilken tür yok', () {
      final p = ProfilePictureMappers.picture({
        'durum': 'acik',
        'tur': 'fotograf',
        'adres': 'http://x/y.jpg',
        'avatarlar': [
          {'id': '', 'ad': 'Boş'},
          {'id': 'a2', 'ad': 'Kedi', 'adres': 'ftp://x'},
        ],
      });
      expect(p.url, isNull);
      expect(p.avatars.single, const ProfileAvatarOption(id: 'a2', name: 'Kedi'));
      expect(ProfilePictureMappers.picture({'durum': 'yakinda', 'tur': 'avatar'}).kind, isNull);
    });

    test('tur yok: kaldırılamaz; avatarlar boş ve fotoğraf yok → düğme yok', () {
      final p = ProfilePictureMappers.picture({'durum': 'acik', 'tur': 'yok', 'fotografYuklenebilir': false, 'avatarlar': <Object>[]});
      expect(p.removable, isFalse);
      expect(p.changeable, isFalse);
    });
  });

  test('GET: önce oturumlu GET, X-Oturum-Token başlıkta, cocukId sorguda; Idempotency-Key yok', () async {
    final (svc, adapter) = await _service({
      'GET $_root': [(200, _dto(foto: false))],
    });
    final p = (await svc.picture(childId: 'c1')).dataOrNull!;
    expect(adapter.calls, [_profile, 'GET $_root']);
    expect(adapter.headers.last[LiveProfilePictureService.sessionHeader], 'rt-1');
    expect(adapter.headers.last.containsKey(LiveProfilePictureService.idempotencyHeader), isFalse);
    expect(adapter.queries.last, {'cocukId': 'c1'});
    expect(p.photoUploadable, isFalse);
  });

  test('GET 404 (uç yok): hata döner', () async {
    final (svc, _) = await _service({});
    expect((await svc.picture()).errorOrNull, isA<NotFoundException>());
  });

  test('PUT avatar: gövde, sorgu, X-Oturum-Token ve Idempotency-Key', () async {
    final (svc, adapter) = await _service({
      'PUT $_root/avatar': [(200, _dto())],
    });
    final r = await svc.selectAvatar('a1', childId: 'c1', key: 'key-1');
    expect(r, isA<Success<ProfilePicture>>());
    expect(adapter.calls.last, 'PUT $_root/avatar');
    expect(adapter.queries.last, {'cocukId': 'c1'});
    expect(adapter.headers.last[LiveProfilePictureService.sessionHeader], 'rt-1');
    expect(adapter.headers.last[LiveProfilePictureService.idempotencyHeader], 'key-1');
    expect(jsonDecode(utf8.decode(adapter.bodies.last)), {'avatarId': 'a1'});
  });

  test('POST fotoğraf: multipart `dosya`, key\'den türeyen sabit sınır, başlıklar', () async {
    final (svc, adapter) = await _service({
      'POST $_root/fotograf': [(200, _dto(tur: 'fotograf', avatarId: null, adres: 'https://hesap.bursa.bel.tr/f/1.jpg'))],
    });
    final p = (await svc.uploadPhoto(path: '/tmp/a.jpg', mime: 'image/jpeg', key: 'key-2')).dataOrNull!;
    expect(p.kind, ProfilePictureKind.photo);
    final h = adapter.headers.last;
    expect(h[LiveProfilePictureService.sessionHeader], 'rt-1');
    expect(h[LiveProfilePictureService.idempotencyHeader], 'key-2');
    expect('${h[Headers.contentTypeHeader]}', contains('boundary=${LiveProfilePictureService.boundaryFor('key-2')}'));
    final body = latin1.decode(adapter.bodies.last);
    expect(body, contains('name="dosya"; filename="fotograf.jpg"'));
    expect(body, contains('Content-Type: image/jpeg'));
    expect(body, isNot(contains('a.jpg"')), reason: 'özgün dosya adı gönderilmez');
  });

  test('DELETE: sorgu ve key; 401 oturum.gecersiz güncel token ile bir kez tekrar', () async {
    final (svc, adapter) = await _service(
      {
        'DELETE $_root': [
          (401, {'kod': 'oturum.gecersiz'}),
          (200, _dto(tur: 'yok', avatarId: null)),
        ],
      },
      tokens: ['eski', 'yeni'],
    );
    final p = (await svc.remove(childId: 'c1', key: 'key-3')).dataOrNull!;
    expect(p.kind, ProfilePictureKind.none);
    expect(adapter.calls, [_profile, 'DELETE $_root', _profile, 'DELETE $_root']);
    expect(adapter.headers.last[LiveProfilePictureService.sessionHeader], 'yeni');
    expect(adapter.headers.last[LiveProfilePictureService.idempotencyHeader], 'key-3');
    expect(adapter.queries.last, {'cocukId': 'c1'});
  });

  test('hata kodları: 403 / 404 / 413 / 503 kodu korur', () async {
    final (svc, _) = await _service({
      'POST $_root/fotograf': [
        (403, {'kod': 'profil_gorseli.yas_siniri'}),
        (413, {'kod': 'profil_gorseli.cok_buyuk'}),
      ],
      'PUT $_root/avatar': [
        (404, {'kod': 'profil_gorseli.cocuk_bulunamadi'}),
        (503, {'kod': 'profil_gorseli.kapali'}),
      ],
    });
    final e403 = (await svc.uploadPhoto(path: 'p', mime: 'image/jpeg', key: 'k')).errorOrNull;
    final e413 = (await svc.uploadPhoto(path: 'p', mime: 'image/jpeg', key: 'k')).errorOrNull;
    final e404 = (await svc.selectAvatar('a1', childId: 'x', key: 'k')).errorOrNull;
    final e503 = (await svc.selectAvatar('a1', key: 'k')).errorOrNull;
    expect(e403, isA<ForbiddenException>().having((e) => e.code, 'kod', 'profil_gorseli.yas_siniri'));
    expect(e413, isA<ServerException>().having((e) => e.statusCode, 'durum', 413).having((e) => e.code, 'kod', 'profil_gorseli.cok_buyuk'));
    expect(e404, isA<NotFoundException>().having((e) => e.code, 'kod', 'profil_gorseli.cocuk_bulunamadi'));
    expect(e503, isA<MaintenanceException>().having((e) => e.code, 'kod', 'profil_gorseli.kapali'));
  });

  test('refresh token yok: istek atılmaz, oturum hatası', () async {
    final (svc, adapter) = await _service({}, tokens: ['']);
    expect((await svc.picture()).errorOrNull, isA<UnauthorizedException>());
    expect(adapter.calls, [_profile]);
  });
}
