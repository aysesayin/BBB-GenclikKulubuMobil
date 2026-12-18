import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/app_login_reporter.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/steps_reporter.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends Mock with ChangeNotifier implements SessionController {}

/// Canlı BU'AN adım ve uygulama girişi (docs/entegrasyon/mobil-buan.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<RequestOptions> calls;
  late CacheStore cache;

  Map<String, dynamic> adim(String kod, int esik, int tutar, String durum) =>
      {'kod': kod, 'tur': 'ADIM', 'ad': kod, 'grup': 'GUNLUK', 'tutar': tutar, 'otomatik': true, 'adimEsigi': esik, 'kisiDurumu': durum};

  Future<LiveBuanTasksService> service(Map<String, Object Function(RequestOptions)> routes, {DateTime? now}) async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    calls = [];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          final body = route?.call(o) ?? {'status': 404, 'kod': 'yok'};
          final status = body is Map && body['status'] is int ? body['status'] as int : 200;
          final r = Response<Object?>(requestOptions: o, statusCode: status, data: body);
          if (status >= 400) {
            h.reject(DioException(requestOptions: o, response: r, type: DioExceptionType.badResponse), true);
          } else {
            h.resolve(r, true);
          }
        },
      ),
    );
    return LiveBuanTasksService(
      DioClient(dio: dio, cache: cache, envelope: false),
      deviceId: () => 'kurulum-1',
      stepSource: () => 'HEALTHKIT',
      now: now == null ? null : () => now,
    );
  }

  test('mobil BU\'AN kapalıysa adım ekranı yok (UnavailableException), görev listesi istenmez', () async {
    final s = await service({'GET /buan/mobil-durumu': (_) => {'etkin': false}});
    expect((await s.steps()).errorOrNull, isA<UnavailableException>());
    expect(calls.map((c) => c.path), ['/buan/mobil-durumu']);
  });

  test('hedef: tamamlanmamış en düşük ADIM eşiği; bildirim gövdesi ve kazanılan puan', () async {
    final s = await service({
      'GET /buan/mobil-durumu': (_) => {'etkin': true},
      'GET /buan/gorevler': (_) => [
        adim('ADIM_12K', 12000, 100, 'YAPILABILIR'),
        adim('ADIM_5K', 5000, 20, 'TAMAMLANDI'),
        adim('ADIM_8K', 8000, 50, 'YAPILABILIR'),
      ],
      'POST /buan/adim': (_) => {'tarih': '2026-12-06', 'adimSayisi': 8421, 'guncellendi': true, 'kazanilanPuan': 50},
    });
    final summary = (await s.steps()).dataOrNull!;
    expect((summary.goal, summary.reward, summary.claimed), (8000, 50, false));

    final r = (await s.reportSteps(date: '2026-12-06', steps: 8421)).dataOrNull!;
    final post = calls.firstWhere((c) => c.path == '/buan/adim');
    expect(post.data, {'tarih': '2026-12-06', 'adimSayisi': 8421, 'cihazKimligi': 'kurulum-1', 'kaynak': 'HEALTHKIT'});
    expect(r.steps, 8421);
    expect(r.awarded, 50);
  });

  test('bildirim işlendi, özet okunamadı: hedef 0 ("bilinmiyor"), adım ve kazanılan puan yanıttan', () async {
    final s = await service({
      'GET /buan/mobil-durumu': (_) => {'status': 500, 'kod': 'x'},
      'POST /buan/adim': (_) => {'tarih': '2026-12-06', 'adimSayisi': 8421, 'kazanilanPuan': 50},
    });
    final r = (await s.reportSteps(date: '2026-12-06', steps: 8421)).dataOrNull!;
    expect((r.goal, r.steps, r.awarded), (0, 8421, 50));
  });

  test('onay bekleyen eşik yeniden alınamaz: hedef tamam, ödül onay bekliyor', () async {
    final s = await service({
      'GET /buan/mobil-durumu': (_) => {'etkin': true},
      'GET /buan/gorevler': (_) => [adim('ADIM_8K', 8000, 50, 'ONAY_BEKLIYOR')],
    });
    final summary = (await s.steps()).dataOrNull!;
    expect((summary.goal, summary.claimed, summary.pendingApproval), (8000, true, true));
  });

  group('bildirimde işlenen eşik (haftada 3: listede hâlâ yapılabilir)', () {
    Map<String, Object> reply(String durum, {int pending = 0}) => {
      'tarih': '2026-12-07',
      'adimSayisi': 8421,
      'guncellendi': false,
      'kazanilanPuan': 0,
      'onayBekleyenPuan': pending,
      'gorevler': [
        {'gorevKodu': 'ADIM_8K', 'durum': durum, 'puan': 50},
      ],
    };

    Future<LiveBuanTasksService> withTasks(Map<String, Object> answer, List<Map<String, dynamic>> tasks) => service({
      'GET /buan/mobil-durumu': (_) => {'etkin': true},
      'GET /buan/gorevler': (_) => tasks,
      'POST /buan/adim': (_) => answer,
    }, now: DateTime(2026, 12, 7, 15));

    test('bugün zaten işlendiyse yeniden alınamaz: hedef sonraki eşiğe geçer; dünün bildirimi etkilemez', () async {
      final s = await withTasks(reply('ZATEN_ISLENDI'), [adim('ADIM_8K', 8000, 50, 'YAPILABILIR'), adim('ADIM_12K', 12000, 100, 'YAPILABILIR')]);
      final today = (await s.reportSteps(date: '2026-12-07', steps: 8421)).dataOrNull!;
      expect((today.goal, today.reward, today.claimed), (12000, 100, false));
      final yesterday = (await s.reportSteps(date: '2026-12-06', steps: 8421)).dataOrNull!;
      expect((yesterday.goal, yesterday.claimed), (8000, false), reason: 'dünün sonucu bugünün eşiğini kapatmaz');
    });

    test('bu bildirimle onaya düştüyse: ödül alındı, onay bekliyor', () async {
      final s = await withTasks(reply('ONAY_BEKLIYOR', pending: 50), [adim('ADIM_8K', 8000, 50, 'YAPILABILIR')]);
      final r = (await s.reportSteps(date: '2026-12-07', steps: 8421)).dataOrNull!;
      expect((r.goal, r.claimed, r.pendingApproval), (8000, true, true));
    });
  });

  test('web kanallı oturum → 403 buan.mobil_kanal_gerekli', () async {
    final s = await service({
      'POST /buan/adim': (_) => {'status': 403, 'kod': 'buan.mobil_kanal_gerekli', 'title': 'Mobil giriş gerekli'},
    });
    final e = (await s.reportSteps(date: '2026-12-06', steps: 10)).errorOrNull;
    expect(e, isA<ForbiddenException>());
    expect(e?.code, 'buan.mobil_kanal_gerekli');
  });

  test('uygulama girişi: oturum açıkken günde bir; ağ hatasında ertesi açılışta yeniden denenir', () async {
    var fail = true;
    final s = await service({
      'POST /buan/uygulama-girisi': (_) => fail ? {'status': 500, 'kod': 'x'} : {'kazanilanPuan': 10},
    });
    final session = _Session();
    when(() => session.isGuest).thenReturn(false);
    var day = DateTime(2026, 12, 6, 9);
    final reporter = BuanAppLoginReporter(session: session, cache: cache, send: s.appLogin, clock: () => day);

    await reporter.report();
    fail = false;
    await reporter.report();
    await reporter.report();
    final sent = calls.where((c) => c.path == '/buan/uygulama-girisi').toList();
    expect(sent, hasLength(2), reason: 'hata sonrası bir kez daha, başarıdan sonra o gün yok');
    expect(sent.last.data, {'cihazKimligi': 'kurulum-1'});

    day = day.add(const Duration(days: 1));
    await reporter.report();
    expect(calls.where((c) => c.path == '/buan/uygulama-girisi'), hasLength(3));

    when(() => session.isGuest).thenReturn(true);
    day = day.add(const Duration(days: 1));
    await reporter.report();
    expect(calls.where((c) => c.path == '/buan/uygulama-girisi'), hasLength(3), reason: 'misafirde gönderilmez');
  });

  test('uygulama girişi: 429 (rate_limit.asildi) günü kapatmaz, sonraki açılışta yeniden denenir; başarıda liste olayı', () async {
    var limited = true;
    final s = await service({
      'POST /buan/uygulama-girisi': (_) =>
          limited ? {'status': 429, 'kod': 'rate_limit.asildi', 'title': 'Çok fazla istek'} : {'kazanilanPuan': 10},
    });
    final session = _Session();
    when(() => session.isGuest).thenReturn(false);
    final reporter = BuanAppLoginReporter(session: session, cache: cache, send: s.appLogin, clock: () => DateTime(2026, 12, 6, 9));
    var events = 0;
    void onEvent() => events++;
    BuanTaskEvents.changes.addListener(onEvent);
    addTearDown(() => BuanTaskEvents.changes.removeListener(onEvent));
    int sent() => calls.where((c) => c.path == '/buan/uygulama-girisi').length;

    await reporter.report();
    expect((sent(), events), (1, 0));
    limited = false;
    await reporter.report();
    expect((sent(), events), (2, 1), reason: 'istek işlenmemişti: günün puanı yanmaz');
    await reporter.report();
    expect(sent(), 2);
  });

  test('uygulama girişi: aynı gün başka hesap da gönderir; çıkışta silinir; web kanalı günü kapatmaz', () async {
    var web = false;
    final s = await service({
      'POST /buan/uygulama-girisi': (_) =>
          web ? {'status': 403, 'kod': 'buan.mobil_kanal_gerekli', 'title': 'Mobil giriş gerekli'} : {'kazanilanPuan': 10},
    });
    final session = _Session();
    when(() => session.isGuest).thenReturn(false);
    when(() => session.user).thenReturn(const SessionUser(id: 'a', firstName: 'A', lastName: ''));
    final reporter = BuanAppLoginReporter(session: session, cache: cache, send: s.appLogin, clock: () => DateTime(2026, 12, 6, 9));
    int sent() => calls.where((c) => c.path == '/buan/uygulama-girisi').length;

    await reporter.report();
    await reporter.report();
    expect(sent(), 1);

    when(() => session.user).thenReturn(const SessionUser(id: 'b', firstName: 'B', lastName: ''));
    await reporter.report();
    expect(sent(), 2, reason: 'aynı cihazda ikinci hesap o gün yine gönderir');

    await cache.clearApiCache(); // çıkış
    when(() => session.user).thenReturn(const SessionUser(id: 'a', firstName: 'A', lastName: ''));
    web = true;
    await reporter.report();
    expect(sent(), 3, reason: 'çıkışta gün kaydı silinir');

    web = false; // aynı gün mobil girişle yeniden oturum
    await reporter.report();
    expect(sent(), 4, reason: 'mobil_kanal_gerekli günü kapatmaz');
    await reporter.report();
    expect(sent(), 4);
  });
  test('adım raporlayıcısı: açılışta günün toplamı, artmadıkça yeniden yok; dün bir kez; mobil kapalıysa gün kapanır', () async {
    var off = false;
    final s = await service({
      'POST /buan/adim': (_) => off
          ? {'status': 503, 'kod': 'buan.mobil_kapali', 'title': 'Kapalı'}
          : {'adimSayisi': 0, 'kazanilanPuan': 0, 'gorevler': <Object?>[]},
      'GET /buan/mobil-durumu': (_) => {'etkin': true},
      'GET /buan/gorevler': (_) => [adim('adim-5000', 5000, 20, 'YAPILABILIR')],
    }, now: DateTime(2026, 12, 6, 9));
    final session = _Session();
    when(() => session.isGuest).thenReturn(false);
    when(() => session.user).thenReturn(const SessionUser(id: 'a', firstName: 'A', lastName: ''));
    var now = DateTime(2026, 12, 6, 9);
    var today = 4200;
    final reporter = BuanStepsReporter(
      session: session,
      cache: cache,
      today: () async => today,
      yesterday: () async => 9100,
      send: s.reportSteps,
      clock: () => now,
      minInterval: Duration.zero,
    );
    List<Object?> bodies() => [for (final c in calls.where((c) => c.path == '/buan/adim')) (c.data as Map)['adimSayisi']];

    await reporter.report();
    expect(bodies(), [9100, 4200]);
    expect((calls.firstWhere((c) => c.path == '/buan/adim').data as Map)['tarih'], '2026-12-05');

    await reporter.report();
    expect(bodies(), [9100, 4200], reason: 'toplam artmadıysa gönderilmez, dün tekrar gönderilmez');

    today = 6100;
    await reporter.report();
    expect(bodies(), [9100, 4200, 6100]);

    off = true;
    now = DateTime(2026, 12, 7, 9);
    await reporter.report();
    final n = bodies().length;
    today = 7000;
    await reporter.report();
    expect(bodies(), hasLength(n), reason: 'mobil_kapali o günü kapatır');

    when(() => session.isGuest).thenReturn(true);
    now = DateTime(2026, 12, 8, 9);
    off = false;
    await reporter.report();
    expect(bodies(), hasLength(n), reason: 'misafirde gönderilmez');
  });

  test('adım raporlayıcısı: tavanı aşan toplam gönderilmez; dünün 422 tavan yanıtı her öne gelişte yinelenmez', () async {
    var ceiling = false;
    final s = await service({
      'POST /buan/adim': (_) => ceiling
          ? {'status': 422, 'kod': 'buan.adim_tavan_asildi', 'title': 'Tavan aşıldı'}
          : {'adimSayisi': 0, 'kazanilanPuan': 0, 'gorevler': <Object?>[]},
      'GET /buan/mobil-durumu': (_) => {'etkin': true},
      'GET /buan/gorevler': (_) => [adim('adim-5000', 5000, 20, 'YAPILABILIR')],
    }, now: DateTime(2026, 12, 6, 9));
    final session = _Session();
    when(() => session.isGuest).thenReturn(false);
    when(() => session.user).thenReturn(const SessionUser(id: 'a', firstName: 'A', lastName: ''));
    var now = DateTime(2026, 12, 6, 9);
    var today = 500000;
    var yesterday = 500000;
    final reporter = BuanStepsReporter(
      session: session,
      cache: cache,
      today: () async => today,
      yesterday: () async => yesterday,
      send: s.reportSteps,
      clock: () => now,
      minInterval: Duration.zero,
    );
    List<Object?> bodies() => [for (final c in calls.where((c) => c.path == '/buan/adim')) (c.data as Map)['adimSayisi']];

    await reporter.report();
    expect(bodies(), isEmpty, reason: '500 bin ne bugün ne dün için gönderilir');

    // Sunucu yine de tavan derse dünün toplamı bir kez denenir, sonra gün kapanır.
    ceiling = true;
    yesterday = 90000;
    today = 0;
    now = DateTime(2026, 12, 7, 9);
    await reporter.report();
    await reporter.report();
    expect(bodies(), [90000]);
  });

  test('eşleyici: yeni API alanları (turVerisi eşiği, tamamlamaBicimi, yuzey, SANS onaysız)', () {
    final tasks = BuanMappers.groups([
      {'kod': 'adim-8000', 'tur': 'ADIM', 'ad': 'Günlük adım', 'grup': 'GUNLUK', 'tutar': 50, 'yuzey': 'UYGULAMA',
        'onayGerekir': false, 'otomatik': false, 'tamamlamaBicimi': 'OLAY', 'turVerisi': {'esik': 8000}},
      {'kod': 'sans', 'tur': 'SANS', 'ad': 'Günün şansı', 'grup': 'GUNLUK', 'tutar': 10, 'yuzey': 'HER_IKISI',
        'onayGerekir': true, 'tamamlamaBicimi': 'SANS', 'sansDilimleri': [10, 50, 100]},
      {'kod': 'web', 'tur': 'WEB_GIRIS', 'ad': 'Siteye giriş', 'grup': 'GUNLUK', 'tutar': 5, 'yuzey': 'WEB', 'tamamlamaBicimi': 'OLAY'},
      {'kod': 'video', 'tur': 'VIDEO_IZLE', 'ad': 'İzle', 'grup': 'GUNLUK', 'tutar': 5, 'yuzey': 'HER_IKISI', 'tamamlamaBicimi': 'IZLEME',
        'turVerisi': {'videoKimligi': 'abc123XYZ', 'sureSaniye': 60}},
      {'kod': 'insta', 'tur': 'SOSYAL_TAKIP', 'ad': 'Instagram', 'grup': 'TEK_SEFERLIK', 'tutar': 25, 'metinGerekir': true,
        'tamamlamaBicimi': 'BEYAN'},
    ]).expand((g) => g.tasks).toList();
    final byId = {for (final t in tasks) t.id: t};
    expect(byId.containsKey('web'), isFalse, reason: 'yalnız web görevi uygulamada yok');
    expect(byId['adim-8000']!.stepGoal, 8000);
    expect(byId['adim-8000']!.automatic, isTrue);
    expect(byId['adim-8000']!.needsApproval, isFalse);
    expect(byId['sans']!.needsApproval, isFalse);
    expect(byId['insta']!.type, BuanTaskType.declare);
    expect(byId['insta']!.requiresText, isTrue);
    expect(BuanMappers.listable(byId['video']!, mobile: true), isTrue, reason: 'izle kazan oynatıcıda tamamlanır');
    expect(BuanMappers.listable(byId['adim-8000']!, mobile: true), isTrue);
    expect(BuanMappers.listable(byId['adim-8000']!, mobile: false), isFalse);
  });

  test('eşleyici: karo rengi tasarımdaki gibi türden (adım 5, izle 3, şans 6, anket 1); beyan başlıktan, yoksa koddan', () {
    final tasks = BuanMappers.groups([
      {'kod': 'bir-adim-at', 'tur': 'ADIM', 'ad': 'Adım At', 'grup': 'GUNLUK', 'adimEsigi': 8000},
      {'kod': 'video', 'tur': 'VIDEO_IZLE', 'ad': 'Haftanın videosu', 'grup': 'GUNLUK', 'turVerisi': {'videoKimligi': 'abc123XYZ', 'sureSaniye': 60}},
      {'kod': 'sans', 'tur': 'SANS', 'ad': 'Günün şansı', 'grup': 'GUNLUK'},
      {'kod': 'cevapla-kazan', 'tur': 'ANKET', 'ad': 'Cevapla Kazan', 'grup': 'HAFTALIK'},
      {'kod': 'izle-beyan', 'tur': 'BEYAN', 'ad': 'Tanıtım videosunu izle', 'grup': 'HAFTALIK'},
      {'kod': 'kitap', 'tur': 'BEYAN', 'ad': 'Kütüphanede kitap oku', 'grup': 'HAFTALIK'},
    ]).expand((g) => g.tasks).toList();
    final tile = {for (final t in tasks) t.id: t.tile};
    expect(tile['bir-adim-at'], 5);
    expect(tile['video'], 3);
    expect(tile['sans'], 6);
    expect(tile['cevapla-kazan'], 1);
    expect(tile['izle-beyan'], 3, reason: 'beyan görevi başlığındaki "izle" ile İzle Kazan rengi');
    expect(tile['kitap'], ContentMappers.toneIndex('kitap'), reason: 'tasarımda karşılığı yok: koddan');
  });
}
