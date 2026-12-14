import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_survey_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/survey_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sunucunun `AnketFormu` örneği (varsayılan "Memnuniyet Anketi" şablonu, sorular karışık sırada).
Map<String, dynamic> formJson({bool answerable = true}) => {
  'gonderimId': 'g-1',
  'anketAdi': 'Memnuniyet Anketi',
  'aciklama': 'Görüşleriniz hizmetlerimizi geliştirmemize yardımcı olur.',
  'sonGecerlilik': '2026-12-16T09:00:00Z',
  'programAdi': 'Yetişkin Yüzme Kursu',
  'durum': 'GONDERILDI',
  'yanitlanabilirMi': answerable,
  'sorular': [
    {'soruId': 's5', 'soruMetni': 'Görüş ve önerileriniz', 'soruTipi': 'ACIK_UCLU', 'secenekler': null, 'zorunluMu': false, 'siraNo': 5},
    {'soruId': 's1', 'soruMetni': 'Genel olarak ne kadar memnun kaldınız?', 'soruTipi': 'PUAN_1_5', 'secenekler': null, 'zorunluMu': true, 'siraNo': 1},
    {'soruId': 's4', 'soruMetni': 'Tekrar katılır mısınız?', 'soruTipi': 'EVET_HAYIR', 'secenekler': null, 'zorunluMu': true, 'siraNo': 4},
    {'soruId': 's3', 'soruMetni': 'En çok neyi geliştirelim?', 'soruTipi': 'SECIM', 'secenekler': ['Saatler', 'Tesis'], 'zorunluMu': false, 'siraNo': 3},
    {'soruId': 's2', 'soruMetni': 'Eski sürüm', 'soruTipi': 2, 'secenekler': null, 'zorunluMu': false, 'siraNo': 2},
  ],
};

/// Sahte canlı sunucu: `METHOD /yol` → (durum, gövde). İstekleri kaydeder.
class _FakeServer {
  _FakeServer(this.routes);
  final Map<String, (int, Object?) Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final (status, body) = routes['${o.method} ${o.path}']?.call(o) ?? (404, {'title': 'yok', 'status': 404});
          final response = Response<Object?>(requestOptions: o, statusCode: status, data: body);
          if (status >= 400) return h.reject(DioException(requestOptions: o, response: response, type: DioExceptionType.badResponse));
          h.resolve(response, true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SurveyMappers', () {
    test('AnketOzeti → SurveySummary (program silinmişse ad yok)', () {
      final s = SurveyMappers.summary({
        'gonderimId': 'g-1',
        'programId': 'p-1',
        'durum': 'GONDERILDI',
        'gonderimTarihi': '2026-12-02T09:00:00Z',
        'sonGecerlilik': '2026-12-16T09:00:00Z',
        'programAdi': null,
      });
      expect(s.id, 'g-1');
      expect(s.programName, isNull);
      expect(s.deadline, DateTime.utc(2026, 12, 16, 9).toLocal());
    });

    test('AnketFormu → SurveyForm: siraNo sırası, tip adı ya da sayısı, seçenekler, zorunluluk', () {
      final f = SurveyMappers.form(formJson());
      expect(f.id, 'g-1');
      expect(f.title, 'Memnuniyet Anketi');
      expect(f.programName, 'Yetişkin Yüzme Kursu');
      expect(f.answerable, isTrue);
      expect(f.questions.map((q) => q.id), ['s1', 's2', 's3', 's4', 's5']);
      expect(f.questions.map((q) => q.type), [
        SurveyQuestionType.rating,
        SurveyQuestionType.yesNo,
        SurveyQuestionType.choice,
        SurveyQuestionType.yesNo,
        SurveyQuestionType.text,
      ]);
      expect(f.questions[2].options, ['Saatler', 'Tesis']);
      expect(f.questions.map((q) => q.mandatory), [true, false, false, true, false]);
      expect(SurveyMappers.form(formJson(answerable: false)).answerable, isFalse);
      expect(SurveyMappers.question(const {'soruId': 'x', 'soruTipi': 'YENI'}).type, SurveyQuestionType.unknown);
    });

    test('yanıt gövdesi: puan ya da metin, boş alan gönderilmez', () {
      expect(SurveyMappers.answer(const SurveyAnswer(questionId: 's1', rating: 4)), {'soruId': 's1', 'puan': 4});
      expect(SurveyMappers.answer(const SurveyAnswer(questionId: 's4', text: SurveyAnswer.yes)), {'soruId': 's4', 'metin': 'EVET'});
    });
  });

  group('LiveSurveyService', () {
    test('bekleyenler → anket/bekleyenler (düz dizi)', () async {
      final live = _FakeServer({
        'GET /anket/bekleyenler': (_) => (
          200,
          [
            {'gonderimId': 'g-1', 'programId': 'p-1', 'durum': 'GONDERILDI', 'sonGecerlilik': '2026-12-16T09:00:00Z', 'programAdi': 'Yüzme'},
            {'gonderimId': 'g-2', 'programId': 'p-2', 'durum': 'GONDERILDI', 'sonGecerlilik': '2026-12-20T09:00:00Z', 'programAdi': null},
          ],
        ),
      });
      final r = await LiveSurveyService(await live.client()).pending();
      expect((r as Success<List<SurveySummary>>).data.map((s) => (s.id, s.programName)), [('g-1', 'Yüzme'), ('g-2', null)]);
    });

    test('form → anket/{id}', () async {
      final live = _FakeServer({'GET /anket/g-1': (_) => (200, formJson())});
      final r = await LiveSurveyService(await live.client()).form('g-1');
      expect((r as Success<SurveyForm>).data.questions.length, 5);
    });

    test('yanıt → POST anket/{id}/yanit {yanitlar}; 422 → ValidationException', () async {
      final live = _FakeServer({
        'POST /anket/g-1/yanit': (_) => (200, {'basarili': true, 'yanitSayisi': 2}),
        'POST /anket/g-2/yanit': (_) => (422, {'title': 'Zorunlu soru eksik', 'status': 422, 'kod': 'anket.zorunlu_eksik'}),
      });
      final svc = LiveSurveyService(await live.client());
      const answers = [SurveyAnswer(questionId: 's1', rating: 5), SurveyAnswer(questionId: 's4', text: 'HAYIR')];

      expect(await svc.submit('g-1', answers), isA<Success<void>>());
      final body = live.calls.single.data;
      expect(body is String ? jsonDecode(body) : body, {
        'yanitlar': [
          {'soruId': 's1', 'puan': 5},
          {'soruId': 's4', 'metin': 'HAYIR'},
        ],
      });

      final failed = await svc.submit('g-2', answers);
      expect((failed as Failure).error, isA<ValidationException>());
    });

    test('yanıtın BU\'AN kazanımı (buanKazanim): YAZILACAK tutarla, ONAY_BEKLIYOR incelemede; yoksa null', () async {
      final live = _FakeServer({
        'POST /anket/g-1/yanit': (_) => (200, {'basarili': true, 'yanitSayisi': 1, 'buanKazanim': {'tutar': 25, 'durum': 'YAZILACAK'}}),
        'POST /anket/g-2/yanit': (_) => (200, {'basarili': true, 'buanKazanim': {'tutar': 40, 'durum': 'ONAY_BEKLIYOR'}}),
        'POST /anket/g-3/yanit': (_) => (200, {'basarili': true, 'buanKazanim': null}),
      });
      final svc = LiveSurveyService(await live.client());
      const answers = [SurveyAnswer(questionId: 's1', rating: 5)];
      final queued = (await svc.submit('g-1', answers)).dataOrNull!;
      expect((queued.amount, queued.pending), (25, false));
      final pending = (await svc.submit('g-2', answers)).dataOrNull!;
      expect((pending.amount, pending.pending), (40, true));
      final none = await svc.submit('g-3', answers);
      expect(none, isA<Success<SurveyBuanReward?>>());
      expect(none.dataOrNull, isNull);
    });

    test('buanKazanim eşlemesi: tutarsız, bilinmeyen durumlu ya da bozuk kazanım yok sayılır', () {
      expect(SurveyMappers.buanReward(null), isNull);
      expect(SurveyMappers.buanReward('x'), isNull);
      expect(SurveyMappers.buanReward({'tutar': 0, 'durum': 'YAZILACAK'}), isNull);
      expect(SurveyMappers.buanReward({'tutar': 10, 'durum': 'BILINMEYEN'}), isNull);
      expect(SurveyMappers.buanReward({'tutar': 10}), isNull);
      final r = SurveyMappers.buanReward({'tutar': 12.0, 'durum': 'yazilacak'})!;
      expect((r.amount, r.pending), (12, false));
    });

    test('200 + basarili:false da hata sayılır', () async {
      final live = _FakeServer({
        'POST /anket/g-1/yanit': (_) => (200, {'basarili': false, 'hataKodu': 'anket.suresi_doldu', 'mesaj': 'Anketin süresi doldu.'}),
      });
      final r = await LiveSurveyService(await live.client()).submit('g-1', const [SurveyAnswer(questionId: 's1', rating: 3)]);
      final error = (r as Failure).error;
      expect(error, isA<ValidationException>());
      expect(error.code, 'anket.suresi_doldu');
      expect(error.serverMessage, 'Anketin süresi doldu.');
    });
  });

  group('Anket rotaları', () {
    test('liste ve form oturum ister; bağlantılar doğru ekrana açılır', () {
      expect(Routes.survey('g-1'), '/profil/anketler/g-1');
      expect(Routes.isProtected(Routes.surveys), isTrue);
      expect(Routes.isProtected(Routes.survey('g-1')), isTrue);
      expect(routeForLink(const AppLink(type: 'surveys')), Routes.surveys);
      expect(routeForLink(const AppLink(type: 'survey', id: 'g-1')), Routes.survey('g-1'));
      expect(routeForLink(const AppLink(type: 'survey')), Routes.surveys);
      expect(routeForLink(const AppLink(type: 'quiz')), Routes.quiz, reason: 'mock tasarımdaki "Cevapla Kazan" değişmez');
    });
  });
}
