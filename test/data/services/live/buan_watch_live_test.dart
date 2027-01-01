import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/watch_video.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// İzle Kazan (`VIDEO_IZLE`, sözleşme §6.4): görev listesinden video, izleme oturumu (`gerekenSaniye`,
/// `enErkenTamamlamaAni`), tamamlama; sıradaki videolar, yaş kilidi, onaya düşen izleme.
void main() {
  Map<String, Object?> video(
    String code, {
    String id = 'abc123XYZ',
    int sure = 120,
    String? durum,
    String? sonraki,
    int? yuzde,
    String? alt,
    int tutar = 30,
    int? minYas,
  }) => {
    'kod': code,
    'tur': 'VIDEO_IZLE',
    'ad': 'Video $code',
    'altBaslik': ?alt,
    'grup': 'GUNLUK',
    'tutar': tutar,
    'tamamlamaBicimi': 'IZLEME',
    'kisiDurumu': ?durum,
    'sonrakiZaman': ?sonraki,
    'minYas': ?minYas,
    'turVerisi': {'videoKimligi': id, 'sureSaniye': sure, 'izlemeYuzdesi': ?yuzde},
  };
  Map<String, Object?> session(
    String token, {
    Object? gereken = 108,
    String? enErken = '2026-12-11T10:01:48+03:00',
    String sonGecerlilik = '2099-01-01T00:00:00+03:00',
  }) => {
    'izlemeToken': token,
    'videoKimligi': 'abc123XYZ',
    'sureSaniye': 120,
    'gerekenSaniye': gereken,
    'enErkenTamamlamaAni': enErken,
    'sonGecerlilikAni': sonGecerlilik,
  };

  test('görev listesinden video: kod ile ya da ilk yapılabilir; bağlantıdan kimlik; kaynak altBaslik; sıradakiler', () async {
    final server = _FakeServer({
      'GET /buan/gorevler': (_) => [
        {'kod': 'sans', 'tur': 'SANS', 'ad': 'Şans'},
        video('v1', durum: 'TAMAMLANDI', sonraki: '2026-12-12T00:00:00+03:00'),
        video('v2', id: 'https://www.youtube.com/watch?v=Q2w3E4r5T6y', yuzde: 80, alt: 'Bursa Gençlik'),
        video('v3', tutar: 40),
        video('bos', id: ''),
        video('suresiz', sure: 0),
        video('onay', durum: 'ONAY_BEKLIYOR'),
      ],
    });
    final svc = LiveBuanTasksService(await server.client());

    final first = (await svc.currentVideo()).dataOrNull!;
    expect(first.id, 'v2', reason: 'ilk yapılabilir video');
    expect(first.youtubeId, 'Q2w3E4r5T6y');
    expect(first.source, 'Bursa Gençlik');
    expect(first.completeRatio, .8);
    expect(first.durationSec, 120);
    expect(first.reward, 30);
    expect(first.completed, isFalse);
    expect(first.pendingApproval, isFalse);
    // Sıradakiler: öteki yapılabilir videolar (tamamlanan, onaydaki, videosuz ve süresiz görev değil).
    expect(first.upNext.map((u) => (u.id, u.title, u.reward)), [('v3', 'Video v3', 40)]);

    final done = (await svc.currentVideo(taskId: 'v1')).dataOrNull!;
    expect(done.completed, isTrue);
    expect(done.completeRatio, .9);
    expect(done.nextAvailableAt, DateTime.parse('2026-12-12T00:00:00+03:00').toLocal());
    expect(done.upNext.map((u) => u.id), ['v2', 'v3']);

    final pending = (await svc.currentVideo(taskId: 'onay')).dataOrNull!;
    expect((pending.completed, pending.pendingApproval), (true, true));

    // Oynatılamayan (videosuz, süresiz) ya da bilinmeyen / eskimiş kod: kodsuz seçime düşülür (ilk yapılabilir video).
    expect((await svc.currentVideo(taskId: 'bos')).dataOrNull!.id, 'v2', reason: 'videosuz görev oynatılmaz');
    expect((await svc.currentVideo(taskId: 'suresiz')).dataOrNull!.id, 'v2', reason: 'süresiz görev oynatılmaz');
    expect((await svc.currentVideo(taskId: 'yok')).dataOrNull!.id, 'v2', reason: 'pasif görev, eski Keşfet kartı');

    final none = LiveBuanTasksService(
      await _FakeServer({'GET /buan/gorevler': (_) => [video('bos', id: ''), video('suresiz', sure: 0)]}).client(),
    );
    expect((await none.currentVideo()).errorOrNull, isA<UnavailableException>(), reason: 'sayfa açık durmaz');
  });

  test('yaş sınırı tutmayan video: kilit ve yaş aralığı; liste satırı "Otomatik" değil (tamamlama biçimi IZLEME)', () async {
    final server = _FakeServer({
      'GET /buan/gorevler': (_) => [video('v1', durum: 'UYGUN_DEGIL', minYas: 18)],
    });
    final v = (await LiveBuanTasksService(await server.client()).currentVideo()).dataOrNull!;
    expect(v.lock, BuanTaskLock.age);
    expect(v.minAge, 18);
    expect(v.completed, isFalse);
    expect(BuanMappers.task(video('v1')).automatic, isFalse, reason: 'otomatik yalnız tamamlamaBicimi OLAY');
    expect(BuanMappers.task({...video('v1'), 'tamamlamaBicimi': 'OLAY'}).automatic, isTrue);
  });

  test('heartbeat oturumu bir kez açar ve eşiği döner; tamamlama token ile; sonra oturum kapanır', () async {
    var n = 0;
    final server = _FakeServer({
      'POST /buan/gorevler/v1/izleme': (_) => session('tok-${++n}', gereken: 107.2),
      'POST /buan/gorevler/v1/izleme/tamamla': (_) => {'tamamlamaId': 'c1', 'durum': 'YAZILDI', 'tutar': 30, 'sonrakiZaman': '2026-12-12T00:00:00+03:00'},
    });
    final received = DateTime(2026, 12, 11, 10);
    final svc = LiveBuanTasksService(await server.client(), now: () => received);

    final both = await Future.wait([
      svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0),
      svc.videoHeartbeat('v1', positionSec: 1, watchedSec: 1),
    ]);
    final s = both.first.dataOrNull!;
    expect(s.requiredSec, 108, reason: 'gerekenSaniye yukarı yuvarlanır');
    expect(s.earliestCompleteAt, received.add(const Duration(milliseconds: 107200)), reason: 'yanıtın alındığı andan gereken süre');
    expect((await svc.videoHeartbeat('v1', positionSec: 20, watchedSec: 20)).errorOrNull, isNull);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(1), reason: 'yeni oturum öncekini geçersiz kılar');

    final r = (await svc.completeVideo('v1', watchedSec: 110)).dataOrNull!;
    expect(r.awarded, 30);
    expect(r.pending, isFalse);
    expect(r.nextAvailableAt, DateTime.parse('2026-12-12T00:00:00+03:00').toLocal());
    expect(server.of('POST', '/buan/gorevler/v1/izleme/tamamla').single.data, {'izlemeToken': 'tok-1'});

    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2), reason: 'tamamlanan oturum yeniden kullanılmaz');
  });

  test('izleme_erken: hata kalan süreyle döner (bekleme ekranda), oturum korunur; onaya düşen sonuç puan 0, pending', () async {
    var calls = 0;
    final server = _FakeServer({
      'POST /buan/gorevler/v1/izleme': (_) => session('tok'),
      'POST /buan/gorevler/v1/izleme/tamamla': (_) => ++calls == 1
          ? const _Status(422, {'title': 'Erken', 'status': 422, 'kod': 'buan.izleme_erken', 'kalanSaniye': 7})
          : {'tamamlamaId': 'c1', 'durum': 'ONAY_BEKLIYOR', 'tutar': 30},
    });
    final svc = LiveBuanTasksService(await server.client());
    final early = (await svc.completeVideo('v1', watchedSec: 110)).errorOrNull;
    expect(early, isA<ValidationException>().having((e) => e.code, 'code', 'buan.izleme_erken'));
    expect(early!.extras['kalanSaniye'], 7);
    expect(calls, 1, reason: 'servis kendi beklemez; görünüm modeli geri sayımla bekler');

    final r = (await svc.completeVideo('v1', watchedSec: 110)).dataOrNull!;
    expect(calls, 2);
    expect((r.awarded, r.pending), (0, true));
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(1), reason: 'aynı token ile yeniden denendi');
    expect(server.of('POST', '/buan/gorevler/v1/izleme/tamamla').map((o) => o.data), [
      {'izlemeToken': 'tok'},
      {'izlemeToken': 'tok'},
    ]);
  });

  test('izleme_gecersiz: oturum bırakılır, sonraki oynatma yenisini açar; geçici hatada oturum korunur', () async {
    var n = 0;
    var fail = 'gecersiz';
    final server = _FakeServer({
      'POST /buan/gorevler/v1/izleme': (_) => session('tok-${++n}'),
      'POST /buan/gorevler/v1/izleme/tamamla': (_) => switch (fail) {
        'gecersiz' => const _Status(422, {'title': 'Geçersiz', 'status': 422, 'kod': 'buan.izleme_gecersiz'}),
        _ => const _Status(503, {'title': 'Bakım', 'status': 503, 'kod': 'buan.izleme_kapali'}),
      },
    });
    final svc = LiveBuanTasksService(await server.client());
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect((await svc.completeVideo('v1', watchedSec: 110)).errorOrNull, isA<ValidationException>());
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2));

    fail = 'kapali';
    expect((await svc.completeVideo('v1', watchedSec: 110)).errorOrNull, isNotNull);
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2), reason: 'geçici hatada aynı token yeniden denenir');
  });

  test('oturum yanıtında eşik yoksa heartbeat yine başarılı (görev yüzdesi yedek); token yoksa hata', () async {
    final server = _FakeServer({
      'POST /buan/gorevler/v1/izleme': (_) => session('tok', gereken: null, enErken: null),
      'POST /buan/gorevler/v2/izleme': (_) => {'videoKimligi': 'x'},
    });
    final svc = LiveBuanTasksService(await server.client());
    final s = (await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0)).dataOrNull!;
    expect((s.requiredSec, s.earliestCompleteAt), (null, null));
    expect((await svc.videoHeartbeat('v2', positionSec: 0, watchedSec: 0)).errorOrNull, isNotNull);
  });

  test('görev listesinde oynatılamayan video (kimliksiz ya da süresiz) listelenmez', () {
    final ids = BuanMappers.groups([video('ok'), video('bos', id: ''), video('suresiz', sure: 0)]).expand((g) => g.tasks).map((t) => t.id);
    expect(ids, ['ok']);
  });

  test('sunucu anları cihaz saatiyle karşılaştırılmaz: saat ileride/geride olsa da en erken an yerel, oturum düşmez', () async {
    var n = 0;
    final server = _FakeServer({
      // Sunucu saatine göre oturumun ömrü çoktan dolmuş görünüyor (cihaz saati 1 saat ileride).
      'POST /buan/gorevler/v1/izleme': (_) => session(
        'tok-${++n}',
        gereken: 90,
        enErken: '2026-12-11T09:01:30+03:00',
        sonGecerlilik: '2026-12-11T09:32:00+03:00',
      ),
    });
    final deviceNow = DateTime.parse('2026-12-11T10:00:00+03:00');
    final svc = LiveBuanTasksService(await server.client(), now: () => deviceNow);
    final s = (await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0)).dataOrNull!;
    expect(s.earliestCompleteAt, deviceNow.add(const Duration(seconds: 90)));
    for (var i = 0; i < 3; i++) {
      await svc.videoHeartbeat('v1', positionSec: i, watchedSec: i);
    }
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(1), reason: 'her heartbeat yeni oturum açmaz');
  });

  test('ömrü dolan saklı oturum kullanılmaz: ömür yanıtın alındığı yerel andan; saat ileride ya da geride olsa da aynı', () async {
    // Sunucu: başlangıç 10:00:00Z, gereken 90 sn, video 120 sn → en erken 10:01:30Z, son geçerlilik 10:33:30Z (ömür
    // 90 + 120 + 1800 = 2010 sn). Cihaz saati sunucunun saatinden bağımsız.
    const lifetime = Duration(seconds: 2010);
    for (final skew in const [Duration.zero, Duration(hours: 1), Duration(hours: -1), Duration(days: -3)]) {
      var n = 0;
      final server = _FakeServer({
        'POST /buan/gorevler/v1/izleme': (_) => session(
          'tok-${++n}',
          gereken: 90,
          enErken: '2026-12-11T10:01:30Z',
          sonGecerlilik: '2026-12-11T10:33:30Z',
        ),
        'POST /buan/gorevler/v1/izleme/tamamla': (_) => {'tamamlamaId': 'c1', 'durum': 'YAZILDI', 'tutar': 30},
      });
      final start = DateTime.utc(2026, 12, 11, 10).add(skew);
      var clock = start;
      final svc = LiveBuanTasksService(await server.client(), now: () => clock);

      final s = (await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0)).dataOrNull!;
      expect(s.earliestCompleteAt, start.add(const Duration(seconds: 90)), reason: 'kayma $skew');
      clock = start.add(lifetime - const Duration(seconds: 1));
      await svc.videoHeartbeat('v1', positionSec: 5, watchedSec: 5);
      expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(1), reason: 'ömür içinde aynı oturum (kayma $skew)');

      clock = start.add(lifetime);
      final renewed = (await svc.videoHeartbeat('v1', positionSec: 5, watchedSec: 5)).dataOrNull!;
      expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2), reason: 'ömür doldu: yeni oturum (kayma $skew)');
      expect(renewed.earliestCompleteAt, clock.add(const Duration(seconds: 90)), reason: 'yeni oturumun en erken anı');

      await svc.completeVideo('v1', watchedSec: 110);
      expect(server.of('POST', '/buan/gorevler/v1/izleme/tamamla').single.data, {'izlemeToken': 'tok-2'}, reason: 'eski token gönderilmez');
    }
  });

  test('ömrü dolan oturumla tamamlama eski token\'ı göndermez: yeni oturum açılır', () async {
    var n = 0;
    final server = _FakeServer({
      'POST /buan/gorevler/v1/izleme': (_) => session('tok-${++n}', gereken: 90, enErken: '2026-12-11T10:01:30Z', sonGecerlilik: '2026-12-11T10:33:30Z'),
      'POST /buan/gorevler/v1/izleme/tamamla': (_) => const _Status(422, {'title': 'Erken', 'status': 422, 'kod': 'buan.izleme_erken', 'kalanSaniye': 90}),
    });
    var clock = DateTime.utc(2026, 12, 11, 10);
    final svc = LiveBuanTasksService(await server.client(), now: () => clock);
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    clock = clock.add(const Duration(hours: 1));
    await svc.completeVideo('v1', watchedSec: 110);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2));
    expect(server.of('POST', '/buan/gorevler/v1/izleme/tamamla').single.data, {'izlemeToken': 'tok-2'});
  });

  test('ömür alanları yoksa: yanıtın alındığı an + gereken + video süresi + 30 dk', () async {
    var n = 0;
    final server = _FakeServer({
      'POST /buan/gorevler/v1/izleme': (_) => {'izlemeToken': 'tok-${++n}', 'sureSaniye': 120, 'gerekenSaniye': 90},
    });
    final start = DateTime(2026, 12, 11, 10);
    var clock = start;
    final svc = LiveBuanTasksService(await server.client(), now: () => clock);
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    clock = start.add(const Duration(seconds: 90 + 120 + 1800 - 1));
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(1));
    clock = start.add(const Duration(seconds: 90 + 120 + 1800));
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2));
  });

  test('sunucu kişi başına tek oturum tutar: B açılınca A\'nın token\'ı bırakılır, A\'ya dönünce yeni oturum açılır', () async {
    var n = 0;
    final server = _FakeServer({
      'POST /buan/gorevler/a/izleme': (_) => session('a-${++n}'),
      'POST /buan/gorevler/b/izleme': (_) => session('b-${++n}'),
      'POST /buan/gorevler/a/izleme/tamamla': (_) => {'tamamlamaId': 'c1', 'durum': 'YAZILDI', 'tutar': 30},
    });
    final svc = LiveBuanTasksService(await server.client());
    await svc.videoHeartbeat('a', positionSec: 0, watchedSec: 0);
    await svc.videoHeartbeat('b', positionSec: 0, watchedSec: 0);
    await svc.videoHeartbeat('a', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/a/izleme'), hasLength(2), reason: 'B\'nin oturumu A\'nınkini geçersiz kıldı');
    await svc.completeVideo('a', watchedSec: 110);
    expect(server.of('POST', '/buan/gorevler/a/izleme/tamamla').single.data, {'izlemeToken': 'a-3'});
  });

  test('oturum kapanınca ya da hesap değişince izleme token\'ı bırakılır', () async {
    var n = 0;
    final server = _FakeServer({'POST /buan/gorevler/v1/izleme': (_) => session('tok-${++n}')});
    final session0 = ValueNotifier(0);
    addTearDown(session0.dispose);
    String? user = 'u1';
    final svc = LiveBuanTasksService(await server.client(), session: session0, userId: () => user);
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    session0.value++;
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(1), reason: 'aynı kullanıcı');

    user = null;
    session0.value++;
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(2), reason: 'çıkış: öncekinin token\'ı kullanılmaz');

    svc.clearSessions();
    await svc.videoHeartbeat('v1', positionSec: 0, watchedSec: 0);
    expect(server.of('POST', '/buan/gorevler/v1/izleme'), hasLength(3));
  });

  test('WatchSession düz sınıf: varsayılanlar boş', () {
    const s = WatchSession();
    expect((s.requiredSec, s.earliestCompleteAt), (null, null));
  });
}

/// Hata yanıtı (ProblemDetails gövdesiyle).
class _Status {
  const _Status(this.code, this.body);

  final int code;
  final Object body;
}

/// Yol → yanıt eşlemeli sahte canlı sunucu (zarfsız). Eşleşme yoksa 404 ProblemDetails; [_Status] dönerse o hata.
class _FakeServer {
  _FakeServer(this.routes);

  final Map<String, Object? Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final handler = routes['${o.method} ${o.path}'];
          final data = handler == null ? const _Status(404, {'title': 'yok', 'status': 404, 'kod': 'yok'}) : handler(o);
          if (data is _Status) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: data.code, data: data.body),
                type: DioExceptionType.badResponse,
              ),
              true,
            );
          }
          h.resolve(Response(requestOptions: o, statusCode: 200, data: data));
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String method, String path) => calls.where((c) => c.method == method && c.path == path).toList();
}
