import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/quiz.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kazan görevleri sözleşmesi (gk-buan `docs/entegrasyon/mobil-buan.md` §6): yeni türlerin eşlemesi ve Cevapla Kazan
/// (`BILGI_YARISMASI`) oturum uçları. Gövdeler sözleşmedeki örneklerdir (camelCase, enum adları metin).
void main() {
  Map<String, Object?> quizTask(
    String code, {
    String? durum,
    String? sonraki,
    int hak = 2,
    int? tamamlanan = 1,
    bool otomatik = true,
    String? kategori,
  }) => {
    'kod': code,
    'tur': 'BILGI_YARISMASI',
    'ad': 'Bursa bilgi turu',
    'grup': 'HAFTALIK',
    'tutar': 15,
    'siklikTuru': 'HAFTADA_N',
    'siklikDegeri': 2,
    'tamamlamaBicimi': 'YARISMA',
    'otomatik': otomatik,
    'onayGerekir': false,
    'donemHakki': hak,
    'donemdeTamamlanan': ?tamamlanan,
    'kisiDurumu': ?durum,
    'sonrakiZaman': ?sonraki,
    'turVerisi': {'soruSayisi': 3, 'gecmeEsigi': 2, 'soruSuresiSaniye': 20, 'kategori': ?kategori},
  };

  Map<String, Object?> session({String token = 'tok-1'}) => {
    'yarismaToken': token,
    'sorular': [
      {'id': 'k7Qx2', 'soru': "Bursa'nın plaka kodu kaçtır?", 'secenekler': ['34', '16', '35', '06']},
      {'id': 'p2Lm9', 'soru': 'Osmanlı’nın ilk başkenti?', 'secenekler': ['Bursa', 'Edirne', 'İznik', 'Söğüt']},
      {'id': 'z0Aa1', 'soru': 'Uludağ hangi ilde?', 'secenekler': ['Bursa', 'Bolu', 'Kayseri', 'Erzurum']},
    ],
    'soruSuresiSaniye': 20,
    'azamiCevapSaniye': 42,
    'gecmeEsigi': 2,
    'sonGecerlilikAni': '2026-12-11T09:20:00Z',
  };

  group('eşleyici: yeni türler (§6.3, §6.4)', () {
    final rows = [
      quizTask('bilgi-yarismasi', kategori: 'bursa'),
      {
        'kod': 'fikir-paylas',
        'tur': 'FIKIR',
        'ad': 'Fikrini paylaş',
        'grup': 'HAFTALIK',
        'tutar': 25,
        'tamamlamaBicimi': 'BEYAN',
        'otomatik': false,
        'metinGerekir': true,
        'onayGerekir': true,
        'turVerisi': {
          'konular': ['ULASIM', 'PARK_BAHCE', 'GENCLIK_MERKEZI', 'ETKINLIK', 'CEVRE', 'DIGER'],
        },
      },
      {
        'kod': 'cek-kazan',
        'tur': 'FOTOGRAF',
        'ad': 'Şehrin güzelliğini çek',
        'grup': 'KAMPANYA',
        'tutar': 50,
        'tamamlamaBicimi': 'BEYAN',
        'otomatik': false,
        'onayGerekir': true,
        'turVerisi': {
          'tema': 'GUZELLIK',
          'konular': ['PARK_BAHCE'],
        },
      },
      {
        'kod': 'test-anket-sablon',
        'tur': 'ANKET',
        'ad': 'Memnuniyet anketi',
        'grup': 'TEK_SEFERLIK',
        'tutar': 20,
        'tamamlamaBicimi': 'OLAY',
        'otomatik': true,
        'turVerisi': {'anketSablonuId': '0193b2c4-aaaa-bbbb-cccc-000000000001'},
      },
      {'kod': 'cevapla-kazan', 'tur': 'ANKET', 'ad': 'Cevapla Kazan', 'grup': 'HAFTALIK', 'tutar': 100, 'otomatik': true, 'turVerisi': null},
    ];
    late Map<String, BuanTask> byId;

    setUp(() => byId = {for (final t in BuanMappers.groups(rows).expand((g) => g.tasks)) t.id: t});

    test('tür: BILGI_YARISMASI → quiz, FIKIR → idea, FOTOGRAF → photo; "Cevapla Kazan" adlı ANKET anket kalır', () {
      expect(byId['bilgi-yarismasi']!.type, BuanTaskType.quiz);
      expect(byId['fikir-paylas']!.type, BuanTaskType.idea);
      expect(byId['cek-kazan']!.type, BuanTaskType.photo);
      expect(byId['cevapla-kazan']!.type, BuanTaskType.survey);
    });

    test('YARISMA biçimi "Otomatik" sayılmaz (sunucu otomatik:true gönderse de); OLAY sayılır', () {
      expect(byId['bilgi-yarismasi']!.automatic, isFalse);
      expect(byId['bilgi-yarismasi']!.needsApproval, isFalse);
      expect(byId['test-anket-sablon']!.automatic, isTrue);
      expect(byId['fikir-paylas']!.automatic, isFalse);
      expect(byId['fikir-paylas']!.needsApproval, isTrue);
      expect(BuanMappers.listable(byId['bilgi-yarismasi']!, mobile: false), isTrue);
    });

    test('karo rengi: bilgi yarışması 1, fikir 6, fotoğraf 2', () {
      expect(byId['bilgi-yarismasi']!.tile, 1);
      expect(byId['fikir-paylas']!.tile, 6);
      expect(byId['cek-kazan']!.tile, 2);
    });

    test('turVerisi: yarışma ayarı, konular, tema, anket şablonu; dönem hakkı ve kalan', () {
      final q = byId['bilgi-yarismasi']!;
      expect((q.quizQuestionCount, q.quizPassThreshold, q.quizQuestionSeconds, q.quizCategory), (3, 2, 20, 'BURSA'));
      expect((q.periodQuota, q.periodUsed, q.remainingInPeriod), (2, 1, 1));
      expect(byId['fikir-paylas']!.topics, hasLength(6));
      expect(byId['cek-kazan']!.topics, ['PARK_BAHCE']);
      expect(byId['cek-kazan']!.photoTheme, 'GUZELLIK');
      expect(byId['test-anket-sablon']!.surveyTemplateId, '0193b2c4-aaaa-bbbb-cccc-000000000001');
      expect(byId['cevapla-kazan']!.surveyTemplateId, isNull, reason: 'koşulsuz anket kuralı: herhangi bir anket');
      expect(byId['fikir-paylas']!.quizQuestionCount, isNull);
    });

    test('kalan hak: yapılabilirde en az 1, kilitli ya da bittiğinde 0', () {
      BuanTask t(Map<String, Object?> j) => BuanMappers.task(j);
      expect(t(quizTask('a', tamamlanan: null)).remainingInPeriod, 2, reason: 'oturumsuz: dönemde tamamlanan yok');
      expect(t(quizTask('a', tamamlanan: 2)).remainingInPeriod, 1, reason: 'kişi durumu esas');
      expect(t(quizTask('a', durum: 'TAMAMLANDI', sonraki: '2026-12-14T00:00:00+03:00', tamamlanan: 2)).remainingInPeriod, 0);
    });

    test('Keşfet bağlantısı: yarışma kendi ekranına, görev koduyla', () {
      final link = BuanMappers.homeTask(byId['bilgi-yarismasi']!).link;
      expect((link.type, link.id), ('quiz', 'bilgi-yarismasi'));
      expect(BuanMappers.homeLook(byId['bilgi-yarismasi']!).$1, 'question');
    });
  });

  group('LiveBuanTasksService: Cevapla Kazan (§6.10)', () {
    test('başlat: görev koduyla ya da ilk yapılabilir; sorular, oturum sırası şıklar, doğru şık yok, kalan hak dolu', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [
          {'kod': 'sans', 'tur': 'SANS', 'ad': 'Şans'},
          quizTask('bitti', durum: 'TAMAMLANDI', sonraki: '2026-12-14T00:00:00+03:00', tamamlanan: 2),
          quizTask('bilgi-yarismasi'),
        ],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(),
      });
      final svc = LiveBuanTasksService(await server.client());
      final quiz = (await svc.activeQuiz()).dataOrNull!;
      expect(quiz.id, 'bilgi-yarismasi', reason: 'ilk yapılabilir yarışma');
      expect(quiz.title, 'Bursa bilgi turu');
      expect(quiz.reward, 15);
      expect(quiz.questions.map((q) => q.id), ['k7Qx2', 'p2Lm9', 'z0Aa1']);
      expect(quiz.questions.first.options.map((o) => (o.id, o.label)), [('0', '34'), ('1', '16'), ('2', '35'), ('3', '06')]);
      expect((quiz.timeLimitSec, quiz.maxAnswerSec, quiz.passThreshold), (20, 42, 2));
      expect((quiz.weeklyLimit, quiz.remainingThisWeek), (2, 1));
      expect(quiz.validUntil, DateTime.parse('2026-12-11T09:20:00Z').toLocal());
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma').single.data, isEmpty);

      final byCode = await svc.activeQuiz(taskId: 'bitti');
      expect(byCode.dataOrNull!.questions, isEmpty, reason: 'kilitli görevde oturum açılmaz');
      expect(server.of('POST', '/buan/gorevler/bitti/yarisma'), isEmpty);
      expect(byCode.dataOrNull!.availableAgainAt, DateTime.parse('2026-12-14T00:00:00+03:00').toLocal());
      expect(byCode.dataOrNull!.lock, BuanTaskLock.limit);
      expect(quiz.readingAllowanceSec, isNull, reason: 'yanıtta yoksa ekran 15 sn sayar');
    });

    test('bilinmeyen ya da eskimiş görev kodu (pasif görev, eski Keşfet kartı) → ilk yapılabilir yarışma açılır', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [
          quizTask('bitti', durum: 'TAMAMLANDI', sonraki: '2026-12-14T00:00:00+03:00', tamamlanan: 2),
          quizTask('bilgi-yarismasi'),
        ],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(),
      });
      final svc = LiveBuanTasksService(await server.client());
      final r = await svc.activeQuiz(taskId: 'bilgi-yarismasi-eski');
      expect(r.errorOrNull, isNull);
      expect(r.dataOrNull!.id, 'bilgi-yarismasi');
      expect(r.dataOrNull!.questions, hasLength(3));
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma'), hasLength(1));
    });

    test('başlatma yanıtındaki okuma payı (okumaPayiSaniye) yarışmaya geçer', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => {...session(), 'okumaPayiSaniye': 45},
      });
      final quiz = (await LiveBuanTasksService(await server.client()).activeQuiz()).dataOrNull!;
      expect(quiz.readingAllowanceSec, 45);
    });

    test('oturum kapanınca ya da hesap değişince yarışma token\'ı bırakılır: istek gitmeden "geçersiz"', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(),
        'POST /buan/gorevler/bilgi-yarismasi/yarisma/cevap': (_) => {'dogru': true, 'dogruSecenek': 1, 'sureAsildi': false},
      });
      final session0 = ValueNotifier(0);
      addTearDown(session0.dispose);
      String? user = 'u1';
      final svc = LiveBuanTasksService(await server.client(), session: session0, userId: () => user);
      await svc.activeQuiz();
      // Aynı kullanıcının bildirimi (ör. profil güncellendi) oturumu bırakmaz.
      session0.value++;
      expect((await svc.answer('bilgi-yarismasi', questionId: 'k7Qx2', optionId: '1', elapsedMs: 1)).errorOrNull, isNull);

      user = 'u2';
      session0.value++;
      final after = await svc.answer('bilgi-yarismasi', questionId: 'p2Lm9', optionId: '1', elapsedMs: 1);
      expect(after.errorOrNull?.code, QuizCodes.invalid);
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/cevap'), hasLength(1));

      await svc.activeQuiz();
      svc.clearSessions();
      expect((await svc.completeQuiz('bilgi-yarismasi')).errorOrNull?.code, QuizCodes.invalid);
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/tamamla'), isEmpty);
    });

    test('yarışma görevi yoksa (tür kapalı) "uç yok": ağa yalnız liste için çıkılır', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [
          {'kod': 'cevapla-kazan', 'tur': 'ANKET', 'ad': 'Cevapla Kazan', 'grup': 'HAFTALIK', 'tutar': 100},
        ],
      });
      final svc = LiveBuanTasksService(await server.client());
      expect((await svc.activeQuiz()).errorOrNull, isA<UnavailableException>());
      expect(server.calls, hasLength(1));
    });

    test('yaş uygun değil ya da başlatmada dönem hakkı doldu → sorusuz yarışma, neden ve yeni hak anı', () async {
      var start = 'hak';
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('yas', durum: 'UYGUN_DEGIL'), quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => switch (start) {
          'hak' => const _Status(422, {
            'title': 'Dönem hakkı doldu',
            'status': 422,
            'kod': 'buan.donem_hakki_doldu',
            'sonrakiZaman': '2026-12-14T00:00:00+03:00',
          }),
          _ => const _Status(422, {'title': 'Yaş', 'status': 422, 'kod': 'buan.yas_uygun_degil'}),
        },
      });
      final svc = LiveBuanTasksService(await server.client());
      expect((await svc.activeQuiz(taskId: 'yas')).dataOrNull!.lock, BuanTaskLock.age);

      final full = (await svc.activeQuiz()).dataOrNull!;
      expect(full.remainingThisWeek, 0);
      expect(full.lock, BuanTaskLock.limit);
      expect(full.availableAgainAt, DateTime.parse('2026-12-14T00:00:00+03:00').toLocal());

      start = 'yas';
      expect((await svc.activeQuiz()).dataOrNull!.lock, BuanTaskLock.age);
    });

    test('başlatma hataları kodlarıyla döner: günlük sınır 429, kapalı 503', () async {
      var code = 429;
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => code == 429
            ? const _Status(429, {'title': 'Sınır', 'status': 429, 'kod': 'buan.yarisma_siniri'})
            : const _Status(503, {'title': 'Kapalı', 'status': 503, 'kod': 'buan.yarisma_kapali'}),
      });
      final svc = LiveBuanTasksService(await server.client());
      final limit = (await svc.activeQuiz()).errorOrNull;
      expect(limit, isA<RateLimitException>());
      expect(limit!.code, QuizCodes.dailyLimit);
      code = 503;
      final closed = (await svc.activeQuiz()).errorOrNull;
      expect(closed, isA<MaintenanceException>());
      expect(closed!.code, QuizCodes.closed);
    });

    test('cevap: token, oturum sırası şık (ya da null), süre; sonuç doğru şık ve açıklamayla; puan yok', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(),
        'POST /buan/gorevler/bilgi-yarismasi/yarisma/cevap': (o) => (o.data as Map)['secenek'] == 1
            ? {'dogru': true, 'dogruSecenek': 1, 'aciklama': "Bursa'nın plaka kodu 16'dır.", 'sureAsildi': false}
            : {'dogru': false, 'dogruSecenek': 0, 'aciklama': null, 'sureAsildi': true},
      });
      final svc = LiveBuanTasksService(await server.client());
      await svc.activeQuiz();
      final right = (await svc.answer('bilgi-yarismasi', questionId: 'k7Qx2', optionId: '1', elapsedMs: 8350)).dataOrNull!;
      expect(right.correct, isTrue);
      expect(right.correctOptionId, '1');
      expect(right.explanation, "Bursa'nın plaka kodu 16'dır.");
      expect(right.awarded, 0);
      expect(right.timedOut, isFalse);
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/cevap').last.data, {
        'yarismaToken': 'tok-1',
        'soruId': 'k7Qx2',
        'secenek': 1,
        'sureMs': 8350,
      });

      final late = (await svc.answer('bilgi-yarismasi', questionId: 'p2Lm9', elapsedMs: 900000)).dataOrNull!;
      expect(late.correct, isFalse);
      expect(late.correctOptionId, '0');
      expect(late.explanation, isNull);
      expect(late.timedOut, isTrue);
      final body = server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/cevap').last.data as Map;
      expect(body.containsKey('secenek'), isTrue, reason: 'süre doldu: secenek null gönderilir');
      expect(body['secenek'], isNull);
      expect(body['sureMs'], 600000, reason: 'sözleşme sınırı 0–600000');
    });

    test('oturum yokken ya da süresi dolunca token bırakılır: istek gitmeden "geçersiz", yeni başlatma yeni token', () async {
      var n = 0;
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(token: 'tok-${++n}'),
        'POST /buan/gorevler/bilgi-yarismasi/yarisma/cevap': (_) =>
            const _Status(422, {'title': 'Süre doldu', 'status': 422, 'kod': 'buan.yarisma_suresi_doldu'}),
      });
      final svc = LiveBuanTasksService(await server.client());
      expect(
        (await svc.answer('bilgi-yarismasi', questionId: 'k7Qx2', optionId: '1', elapsedMs: 1)).errorOrNull?.code,
        QuizCodes.invalid,
      );
      expect((await svc.completeQuiz('bilgi-yarismasi')).errorOrNull?.code, QuizCodes.invalid);
      expect(server.calls, isEmpty);

      await svc.activeQuiz();
      expect((await svc.answer('bilgi-yarismasi', questionId: 'k7Qx2', optionId: '1', elapsedMs: 1)).errorOrNull?.code, QuizCodes.expired);
      expect((await svc.answer('bilgi-yarismasi', questionId: 'p2Lm9', optionId: '1', elapsedMs: 1)).errorOrNull?.code, QuizCodes.invalid);
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/cevap'), hasLength(1));

      await svc.activeQuiz();
      await svc.answer('bilgi-yarismasi', questionId: 'k7Qx2', optionId: '1', elapsedMs: 1);
      expect((server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/cevap').last.data as Map)['yarismaToken'], 'tok-2');
    });

    test('tamamla: geçti → yazılan tutar; yazılacak da kazanılmış; yazılamadı bekliyor; ağ hatasında token korunur', () async {
      Object? reply;
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(),
        'POST /buan/gorevler/bilgi-yarismasi/yarisma/tamamla': (_) => reply,
      });
      final svc = LiveBuanTasksService(await server.client());
      Map<String, Object?> passed(String durum) => {
        'dogruSayisi': 3,
        'toplam': 3,
        'gecmeEsigi': 2,
        'gecti': true,
        'tamamlama': {'tamamlamaId': 'c1', 'durum': durum, 'tutar': 15, 'dilimSirasi': null, 'sonrakiZaman': '2026-12-14T00:00:00+03:00'},
      };

      await svc.activeQuiz();
      reply = const _Status(502, {'title': 'Ağ geçidi', 'status': 502});
      expect((await svc.completeQuiz('bilgi-yarismasi')).errorOrNull, isNotNull);
      reply = passed('YAZILDI');
      final ok = (await svc.completeQuiz('bilgi-yarismasi')).dataOrNull!;
      expect(server.of('POST', '/buan/gorevler/bilgi-yarismasi/yarisma/tamamla').map((o) => o.data), [
        {'yarismaToken': 'tok-1'},
        {'yarismaToken': 'tok-1'},
      ], reason: 'aynı token yeniden denenir');
      expect((ok.correct, ok.total, ok.passThreshold, ok.passed, ok.awarded, ok.pending), (3, 3, 2, true, 15, false));
      expect(ok.nextAvailableAt, DateTime.parse('2026-12-14T00:00:00+03:00').toLocal());
      expect((await svc.completeQuiz('bilgi-yarismasi')).errorOrNull?.code, QuizCodes.invalid, reason: 'oturum kapandı');

      await svc.activeQuiz();
      reply = passed('YAZILACAK');
      expect((await svc.completeQuiz('bilgi-yarismasi')).dataOrNull!.awarded, 15);

      await svc.activeQuiz();
      reply = passed('YAZILAMADI');
      final waiting = (await svc.completeQuiz('bilgi-yarismasi')).dataOrNull!;
      expect((waiting.passed, waiting.awarded, waiting.pending), (true, 0, true));
    });

    test('tamamla: eşik geçilmedi → tamamlama null: puan yok', () async {
      final server = _FakeServer({
        'GET /buan/gorevler': (_) => [quizTask('bilgi-yarismasi')],
        'POST /buan/gorevler/bilgi-yarismasi/yarisma': (_) => session(),
        'POST /buan/gorevler/bilgi-yarismasi/yarisma/tamamla': (_) => {
          'dogruSayisi': 1,
          'toplam': 3,
          'gecmeEsigi': 2,
          'gecti': false,
          'tamamlama': null,
        },
      });
      final svc = LiveBuanTasksService(await server.client());
      await svc.activeQuiz();
      final r = (await svc.completeQuiz('bilgi-yarismasi')).dataOrNull!;
      expect((r.correct, r.total, r.passed, r.awarded, r.pending, r.nextAvailableAt), (1, 3, false, 0, false, null));
    });
  });

  group('uç sabitleri', () {
    test('gorevlerim tür süzgeci tekrarlanan parametre; dosya görüntüleme sorgusu', () async {
      final server = _FakeServer({'GET /buan/gorevlerim': (_) => <Object>[], 'GET /dosya/b1': (_) => {'url': 'https://x'}});
      final client = await server.client();
      await client.get(
        LiveEndpoints.buanMyTasks,
        query: {
          'sayfa': 1,
          LiveEndpoints.buanMyTasksType: ['FIKIR', 'FOTOGRAF'],
        },
        parse: Json.ignore,
      );
      expect(server.calls.single.uri.query, 'sayfa=1&tur=FIKIR&tur=FOTOGRAF');
      await client.get(LiveEndpoints.file('b1'), query: LiveEndpoints.fileViewQuery, parse: Json.ignore);
      expect(server.calls.last.uri.query, 'goruntule=true');
      expect(LiveEndpoints.buanQuizStart('a b'), '/buan/gorevler/a%20b/yarisma');
      expect(LiveEndpoints.buanQuizAnswer('k'), '/buan/gorevler/k/yarisma/cevap');
      expect(LiveEndpoints.buanQuizComplete('k'), '/buan/gorevler/k/yarisma/tamamla');
    });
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
