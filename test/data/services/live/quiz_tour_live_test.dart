import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/logging_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_games_service.dart';
import 'package:bbb_genclik_kulubu_app/features/games/quiz/view_model/bursa_quiz_round.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Puansız Bilgi Yarışması turu (web `docs/entegrasyon/mobil-bilgi-yarismasi.md` §2): tur başlatma, şık denetimi ve
/// ProblemDetails `kod`'larının oyun durumlarına eşlenmesi.
void main() {
  late List<RequestOptions> calls;

  Map<String, dynamic> tourBody() => {
    'turId': 'q3J7c1xH0m2Yk9fVt4bLzA',
    'sorular': [
      {
        'id': '01a26386-5578-7fad-b4e9-65ef3660130d',
        'soru': "Bursa'nın plaka kodu kaçtır?",
        'secenekler': [
          {'id': 'Xr8uQ2m0bHc', 'metin': '34'},
          {'id': 'a1Lk9ZtP3wQ', 'metin': '16'},
          {'id': 'N0dS7yVb2Ue', 'metin': '35'},
          {'id': 'pQ4mF6hJ8kA', 'metin': '06'},
        ],
        'kategori': 'BURSA',
        'zorluk': 'KOLAY',
      },
      {'id': 'bozuk', 'soru': '', 'secenekler': <Object>[]},
    ],
    'baslangicAni': '2026-12-20T09:00:00Z',
    'sonGecerlilikAni': '2026-12-20T09:30:00Z',
  };

  /// [routes]: `METHOD /yol` → gövde; `(durum, gövde, başlıklar)` kaydı hata yanıtıdır.
  Future<LiveGamesService> service(Map<String, Object Function(RequestOptions)> routes) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    calls = [];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final body = routes['${o.method} ${o.path}']?.call(o) ?? (404, {'status': 404, 'kod': 'yok'}, const <String, List<String>>{});
          if (body case (final int status, final Object data, final Map<String, List<String>> headers)) {
            final r = Response<Object?>(requestOptions: o, statusCode: status, data: data, headers: Headers.fromMap(headers));
            return h.reject(DioException(requestOptions: o, response: r, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
        },
      ),
    );
    return LiveGamesService(DioClient(dio: dio, cache: cache, envelope: false));
  }

  (int, Map<String, Object?>, Map<String, List<String>>) problem(int status, String kod, {Map<String, List<String>> headers = const {}}) =>
      (status, {'status': status, 'title': kod, 'kod': kod}, headers);

  test('tur başlatma: POST gövdesi {adet, dil}; sorular sırayla, şıklar kimlikleriyle; bozuk soru atlanır', () async {
    final s = await service({'POST /icerik/bilgi-yarismasi/tur': (_) => tourBody()});
    final t = (await s.startQuizTour(count: 10, language: 'en')).dataOrNull!;
    final call = calls.single;
    expect(call.data, {'adet': 10, 'dil': 'en'});
    expect(call.queryParameters, isEmpty, reason: 'turId ve gövde adrese konmaz');
    expect(t.id, 'q3J7c1xH0m2Yk9fVt4bLzA');
    expect(t.questions, hasLength(1));
    expect(t.questions.single.options.map((o) => o.id), ['Xr8uQ2m0bHc', 'a1Lk9ZtP3wQ', 'N0dS7yVb2Ue', 'pQ4mF6hJ8kA']);
    expect(t.expiresAt, DateTime.utc(2026, 12, 20, 9, 30).toLocal());
    // Ekrandaki sıra sunucu sırası; doğru şık denetimden önce bilinmez.
    final round = BursaQuizRound.tour(t.questions.single);
    expect(round.options(en: false), ['34', '16', '35', '06']);
    expect(round.correctSlot, -1);
  });

  test('Türkçe dışındaki her dilde İngilizce istenir', () async {
    final s = await service({'POST /icerik/bilgi-yarismasi/tur': (_) => tourBody()});
    await s.startQuizTour(count: 10, language: 'de');
    expect((calls.single.data as Map)['dil'], 'en');
  });

  test('denetim: turId yalnız gövdede, şık kimliğiyle; sonuç ve açıklama okunur, boş açıklama null', () async {
    var n = 0;
    final s = await service({
      'POST /icerik/bilgi-yarismasi/tur/denetim': (_) => n++ == 0
          ? {'dogruMu': false, 'dogruSikId': 'a1Lk9ZtP3wQ', 'aciklama': "Bursa'nın plaka kodu 16'dır."}
          : {'dogruMu': true, 'dogruSikId': 'a1Lk9ZtP3wQ', 'aciklama': '  '},
    });
    final c = (await s.checkQuizAnswer(tourId: 'T', questionId: 'Q', optionId: 'Xr8uQ2m0bHc')).dataOrNull!;
    expect(calls.single.path, '/icerik/bilgi-yarismasi/tur/denetim');
    expect(calls.single.data, {'turId': 'T', 'soruId': 'Q', 'sikId': 'Xr8uQ2m0bHc'});
    expect(calls.single.uri.query, isEmpty, reason: 'turId adrese konmaz');
    expect(c.correct, isFalse);
    expect(c.correctOptionId, 'a1Lk9ZtP3wQ');
    expect(c.explanation, "Bursa'nın plaka kodu 16'dır.");
    final again = (await s.checkQuizAnswer(tourId: 'T', questionId: 'Q', optionId: 'a1Lk9ZtP3wQ')).dataOrNull!;
    expect(again.correct, isTrue);
    expect(again.explanation, isNull);
  });

  test('hata kodları oyun durumlarına eşlenir; Retry-After saniyesi okunur', () async {
    Future<QuizProblem> check((int, Map<String, Object?>, Map<String, List<String>>) response) async {
      final s = await service({'POST /icerik/bilgi-yarismasi/tur/denetim': (_) => response});
      return QuizProblem.of((await s.checkQuizAnswer(tourId: 'T', questionId: 'Q', optionId: 'S')).errorOrNull!);
    }

    expect(await check(problem(409, 'icerik.bilgi_yarismasi_zaten_denetlendi')), QuizProblem.alreadyChecked);
    expect(await check(problem(404, 'icerik.bilgi_yarismasi_tur_yok')), QuizProblem.tourLost);
    expect(await check(problem(422, 'icerik.bilgi_yarismasi_tur_bitti')), QuizProblem.tourLost);
    expect(await check(problem(422, 'icerik.bilgi_yarismasi_soru_turda_degil')), QuizProblem.tourLost);
    expect(await check(problem(422, 'icerik.bilgi_yarismasi_sik_gecersiz')), QuizProblem.tourLost);
    expect(await check(problem(503, 'icerik.bilgi_yarismasi_kapali')), QuizProblem.closed);
    expect(await check(problem(500, 'sunucu')), QuizProblem.network);

    final s = await service({
      'POST /icerik/bilgi-yarismasi/tur': (_) => problem(429, 'rate_limit.asildi', headers: {'retry-after': ['7']}),
    });
    final e = (await s.startQuizTour(count: 10, language: 'tr')).errorOrNull;
    expect(e, isA<RateLimitException>());
    expect((e! as RateLimitException).retryAfterSeconds, 7);
    expect(QuizProblem.of(e), QuizProblem.rateLimited);

    final daily = await service({'POST /icerik/bilgi-yarismasi/tur': (_) => problem(429, 'icerik.bilgi_yarismasi_tur_siniri')});
    expect(QuizProblem.of((await daily.startQuizTour(count: 10, language: 'tr')).errorOrNull!), QuizProblem.dailyLimit);
  });

  test('istek logunda turId maskelenir', () {
    expect(LoggingInterceptor.mask({'turId': 'gizli', 'soruId': 'Q', 'sikId': 'S'}), {'turId': '***', 'soruId': 'Q', 'sikId': 'S'});
  });
}
