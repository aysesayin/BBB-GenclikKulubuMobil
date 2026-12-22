import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/consent.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/my_rating.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_consent_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_notification_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_rating_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_survey_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bildirim (tümünü oku, okunmamış sayısı, duyuru tercihi), genel anket, herkese açık değerlendirme, Onaylarım ve
/// belge bağlantısı uçları — sözleşmeler backend controller'larından.

/// ProblemDetails reddi (`kod` ile).
class Problem {
  const Problem(this.status, [this.kod = 'yok']);
  final int status;
  final String kod;
}

class _Server {
  _Server(this.routes);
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
          final route = routes['${o.method} ${o.path}'];
          final body = route == null ? const Problem(404) : route(o);
          if (body is Problem) {
            final res = Response<Object?>(requestOptions: o, statusCode: body.status, data: {'title': 'x', 'status': body.status, 'kod': body.kod});
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String method, String path) => calls.where((c) => c.method == method && c.path == path).toList();
}

const _sablon = '0193a0b1-aaaa-7000-8000-0000000000a1';
const _sablon2 = '0193a0b1-aaaa-7000-8000-0000000000a2';

Map<String, dynamic> _genel(String id, {bool yanitlandi = false}) => {
  'sablonId': id,
  'ad': 'Gençlik anketi $id',
  'aciklama': 'Görüşün önemli',
  'yayinBitisAni': '2026-12-31T20:59:00Z',
  'yanitlandi': yanitlandi,
  'sorular': [
    {'soruId': 's2', 'soruMetni': 'Önerin?', 'soruTipi': 'ACIK_UCLU', 'secenekler': null, 'zorunluMu': false, 'siraNo': 2},
    {'soruId': 's1', 'soruMetni': 'Memnun musun?', 'soruTipi': 'PUAN_1_5', 'secenekler': null, 'zorunluMu': true, 'siraNo': 1},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bildirimler', () {
    test('unreadCount → GET bildirimlerim/okunmamis-sayisi {sayi}', () async {
      final server = _Server({
        'GET /bildirimlerim/okunmamis-sayisi': (_) => {'sayi': 7},
      });
      final svc = LiveNotificationService(await server.client(), cache: await CacheStore.create());
      expect((await svc.unreadCount()).dataOrNull, 7);
      expect(server.of('GET', '/bildirimlerim'), isEmpty, reason: 'liste indirilmez');
    });

    test('unreadCount: uç 404 (eski sunucu) → listeden sayılır', () async {
      final server = _Server({
        'GET /bildirimlerim': (_) => [
          {'bildirimId': 'a', 'kanal': 'UYGULAMA_ICI', 'icerik': 'x', 'acildiMi': false},
          {'bildirimId': 'b', 'kanal': 'UYGULAMA_ICI', 'icerik': 'y', 'acildiMi': true},
        ],
      });
      final svc = LiveNotificationService(await server.client(), cache: await CacheStore.create());
      expect((await svc.unreadCount()).dataOrNull, 1);
    });

    test("hedefBaglanti /hesabim/puan → 'points' (Puan hareketleri)", () {
      expect(NotificationMappers.link({'hedefBaglanti': '/hesabim/puan'})!.type, 'points');
      expect(NotificationMappers.link({'hedefBaglanti': '/buan'})!.type, 'buan');
    });

    test('duyuruAcik: okunur, PUT gövdesinde korunur; sunucu döndürmediyse null → gönderilmez', () {
      final on = ProfileMappers.prefs({'duyuruAcik': false, 'ticariIzin': true});
      expect(on.channels!.programAnnouncements, isFalse);
      expect(ProfileMappers.prefsBody(on.channels!)['duyuruAcik'], isFalse);
      final old = ProfileMappers.prefs({'ticariIzin': true});
      expect(old.channels!.programAnnouncements, isNull);
      expect(ProfileMappers.prefsBody(old.channels!).containsKey('duyuruAcik'), isFalse);
      expect(ProfileMappers.prefsBody(const NotificationChannels(programAnnouncements: true))['duyuruAcik'], isTrue);
    });
  });

  group('Genel anketler', () {
    _Server server0() => _Server({
      'GET /anket/bekleyenler': (_) => [
        {'gonderimId': 'g-1', 'programAdi': 'Yüzme', 'sonGecerlilik': '2026-12-20T00:00:00Z'},
      ],
      'GET /anketler/genel': (_) => [_genel(_sablon2, yanitlandi: true), _genel(_sablon)],
      'POST /anketler/genel/$_sablon/yanit': (_) => {'basarili': true, 'yanitSayisi': 2},
    });

    test('pending: program anketleri + genel (önce yanıtlanmamış); form listeden, sorular sıralı', () async {
      final server = server0();
      final svc = LiveSurveyService(await server.client());
      final list = (await svc.pending()).dataOrNull!;
      expect(list.map((s) => s.id), ['g-1', 'genel-$_sablon', 'genel-$_sablon2']);
      expect(list[1].general, isTrue);
      expect(list[1].title, 'Gençlik anketi $_sablon');
      expect(list[1].answered, isFalse);
      expect(list[2].answered, isTrue);

      final form = (await svc.form('genel-$_sablon')).dataOrNull!;
      expect(form.general, isTrue);
      expect(form.answerable, isTrue);
      expect(form.questions.map((q) => q.id), ['s1', 's2']);
      expect(form.questions.first.type, SurveyQuestionType.rating);
      expect(server.of('GET', '/anketler/genel'), hasLength(1), reason: 'form listeden okunur');
    });

    test('submit genel → POST anketler/genel/{sablonId}/yanit {yanitlar}; sonra form salt okunur', () async {
      final server = server0();
      final svc = LiveSurveyService(await server.client());
      await svc.pending();
      final r = await svc.submit('genel-$_sablon', const [SurveyAnswer(questionId: 's1', rating: 4)]);
      expect(r, isA<Success<void>>());
      expect(server.of('POST', '/anketler/genel/$_sablon/yanit').single.data, {
        'yanitlar': [
          {'soruId': 's1', 'puan': 4},
        ],
      });
      expect((await svc.form('genel-$_sablon')).dataOrNull!.answerable, isFalse);
    });

    test('422 anket.zaten_yanitlandi → ValidationException; program anketi eski uca gider', () async {
      final server = _Server({
        'GET /anketler/genel': (_) => [_genel(_sablon)],
        'POST /anketler/genel/$_sablon/yanit': (_) => const Problem(422, 'anket.zaten_yanitlandi'),
        'POST /anket/g-1/yanit': (_) => {'basarili': true, 'yanitSayisi': 1},
      });
      final svc = LiveSurveyService(await server.client());
      final r = await svc.submit('genel-$_sablon', const [SurveyAnswer(questionId: 's1', rating: 5)]);
      expect((r as Failure).error, isA<ValidationException>().having((e) => e.code, 'code', 'anket.zaten_yanitlandi'));
      expect(await svc.submit('g-1', const [SurveyAnswer(questionId: 'q', text: 'EVET')]), isA<Success<void>>());
    });

    test('genel liste okunamazsa yalnız program anketleri; bilinmeyen genel kimlik 404', () async {
      final server = _Server({
        'GET /anket/bekleyenler': (_) => [
          {'gonderimId': 'g-1'},
        ],
      });
      final svc = LiveSurveyService(await server.client());
      expect((await svc.pending()).dataOrNull!.map((s) => s.id), ['g-1']);
      expect((await svc.form('genel-yok')), isA<Failure<SurveyForm>>());
    });

    test('openCount = bekleyen program + yanıtlanmamış genel', () async {
      final client = await server0().client();
      expect((await LiveSurveyService.openCount(client)).dataOrNull, 2);
    });
  });

  group('Değerlendirmeler', () {
    const facilityId = '0193a0b1-bbbb-7000-8000-0000000000f1';
    const programId = '0193a0b1-cccc-7000-8000-0000000000p1';

    Map<String, dynamic> list() => {
      'ortalama': 4.5,
      'toplamDegerlendirme': 12,
      'degerlendirmeler': [
        {
          'id': 'd1',
          'yazarAdi': 'Ayşe K.',
          'puan': 5,
          'yorum': ' Harika ',
          'anonimMi': false,
          'faydaliSayisi': 3,
          'olusturmaAni': '2026-12-01T10:00:00Z',
        },
        {'id': 'd2', 'yazarAdi': null, 'puan': 4, 'yorum': '', 'anonimMi': true, 'faydaliSayisi': 0, 'olusturmaAni': '2026-12-02T10:00:00Z'},
      ],
    };

    test('list → GET degerlendirme/PROGRAM/{id}?sayfa&boyut; anonim yazarsız, boş yorum null', () async {
      final server = _Server({'GET /degerlendirme/PROGRAM/$programId': (_) => list()});
      final svc = LiveRatingService(await server.client());
      final page = (await svc.list(RatingTarget.program, programId, page: 2, size: 10)).dataOrNull!;
      expect(server.calls.single.queryParameters, {'sayfa': 2, 'boyut': 10});
      expect(page.average, 4.5);
      expect(page.total, 12);
      expect(page.items.first.author, 'Ayşe K.');
      expect(page.items.first.comment, 'Harika');
      expect(page.items.last.author, isNull);
      expect(page.items.last.comment, isNull);
    });

    test('tesis slug → tesisler/{slug} yanıtındaki kimlik (bir kez çözülür)', () async {
      final server = _Server({
        'GET /tesisler/merkez-genclik': (_) => {'id': facilityId, 'slug': 'merkez-genclik', 'ad': 'Merkez'},
        'GET /degerlendirme/TESIS/$facilityId': (_) => list(),
      });
      final svc = LiveRatingService(await server.client());
      expect(await svc.list(RatingTarget.facility, 'merkez-genclik'), isA<Success<Object?>>());
      expect(await svc.list(RatingTarget.facility, 'merkez-genclik'), isA<Success<Object?>>());
      expect(server.of('GET', '/tesisler/merkez-genclik'), hasLength(1));
    });

    test('like → BegeniSonucu; kendi yorumu basarili:false → ValidationException; report → POST bildir', () async {
      final server = _Server({
        'POST /degerlendirme/d1/begen': (_) => {'basarili': true, 'begenildi': true, 'faydaliSayisi': 4},
        'POST /degerlendirme/d2/begen': (_) => {'basarili': false, 'hataKodu': 'degerlendirme.kendi', 'mesaj': 'Kendi'},
        'POST /degerlendirme/d1/bildir': (_) => {'basarili': true, 'guncellendi': false},
      });
      final svc = LiveRatingService(await server.client());
      final liked = (await svc.like('d1')).dataOrNull!;
      expect(liked.liked, isTrue);
      expect(liked.helpfulCount, 4);
      expect(((await svc.like('d2')) as Failure).error, isA<ValidationException>());
      expect(await svc.report('d1'), isA<Success<void>>());
    });
  });

  group('Onaylarım ve belge', () {
    test('consents → OnayDurumuGorunumu; bekleyen = güncel değil + metin var', () async {
      final server = _Server({
        'GET /profil/onaylar': (_) => [
          {'tip': 'KVKK', 'metinId': 'm1', 'surum': 2, 'baslik': 'KVKK', 'icerik': 'Metin', 'onaylananSurum': 1, 'onayTarihi': '2026-01-01T00:00:00Z', 'guncelMi': false},
          {'tip': 'AYDINLATMA', 'metinId': 'm2', 'surum': 1, 'baslik': 'Aydınlatma', 'icerik': 'x', 'onaylananSurum': 1, 'onayTarihi': '2026-01-01T00:00:00Z', 'guncelMi': true},
          {'tip': 'SAGLIK_BEYANI', 'metinId': null, 'guncelMi': false},
        ],
        'POST /profil/onaylar': (_) => {'yeniOnaySayisi': 1, 'eksikTipler': <String>[]},
      });
      final svc = LiveConsentService(await server.client());
      final list = (await svc.consents()).dataOrNull!;
      expect(list.map((c) => c.pending), [true, false, false]);
      expect(list.first.given, isTrue, reason: 'eski sürüm onaylıydı → "yeniden onay"');
      expect(list.last.type, ConsentType.healthDeclaration);
      final r = (await svc.approve(['m1'])).dataOrNull!;
      expect(r.newCount, 1);
      expect(server.of('POST', '/profil/onaylar').single.data, {
        'onayMetniIdler': ['m1'],
      });
      expect(server.of('GET', '/profil/onaylar').single.queryParameters, isEmpty);

      // Başvuruda programın kurumunun metinleri (proje kararı 0015): okuma ve onay `?programId=`.
      await svc.consents(programId: 'p1');
      await svc.approve(['m1'], programId: 'p1');
      expect(server.of('GET', '/profil/onaylar').last.queryParameters, {'programId': 'p1'});
      expect(server.of('POST', '/profil/onaylar').last.queryParameters, {'programId': 'p1'});

      // Antrenman kaydı onayı (GK-038): program yok, aidatın gelir sahibi kurumunun seti `?kurumId=`; program varsa o.
      await svc.consents(institutionId: 'k1');
      await svc.approve(['m1'], institutionId: 'k1');
      expect(server.of('GET', '/profil/onaylar').last.queryParameters, {'kurumId': 'k1'});
      expect(server.of('POST', '/profil/onaylar').last.queryParameters, {'kurumId': 'k1'});
      await svc.consents(programId: 'p1', institutionId: 'k1');
      expect(server.of('GET', '/profil/onaylar').last.queryParameters, {'programId': 'p1'});
    });

    test('documentUrl → GET dosya/{id}?goruntule=true → url; 404 dosya.erisilemez; https olmayan adres açılmaz', () async {
      final server = _Server({
        'GET /dosya/b1': (_) => {'url': 'https://depo.test/b1?sig=1'},
        'GET /dosya/b2': (_) => const Problem(404, 'dosya.erisilemez'),
        'GET /dosya/b3': (_) => {'url': 'http://depo.test/b3'},
        'GET /dosya/b4': (_) => {'url': 'intent://depo.test/b4#Intent;scheme=https;end'},
      });
      final svc = LiveConsentService(await server.client());
      expect((await svc.documentUrl('b1')).dataOrNull, Uri.parse('https://depo.test/b1?sig=1'));
      expect(server.calls.first.queryParameters, {'goruntule': true});
      expect(((await svc.documentUrl('b2')) as Failure).error, isA<NotFoundException>());
      expect(((await svc.documentUrl('b3')) as Failure).error, isA<ParseException>());
      expect(((await svc.documentUrl('b4')) as Failure).error, isA<ParseException>());
    });
  });
}
