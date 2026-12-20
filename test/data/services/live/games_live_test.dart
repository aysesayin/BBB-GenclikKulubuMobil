import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_games_service.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı Oyunlar: cihaz içi katalog + BU'AN Oyun görevi (`OYUN`, `oyun-*` kodlu; `BEYAN` geriye uyum) ile puan; Günün
/// Turu puanı `oyun-gunun-turu` / `oyun-haftalik-tur` görevlerinden.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<RequestOptions> calls;

  Map<String, dynamic> gorev(String kod, {int tutar = 100, String durum = 'YAPILABILIR', int hak = 1, int yapilan = 0, String tur = 'BEYAN'}) => {
    'kod': kod,
    'tur': tur,
    'ad': kod,
    'grup': 'GUNLUK',
    'tutar': tutar,
    'siklikTuru': 'N_GUNDE_BIR',
    'siklikDegeri': 1,
    'onayGerekir': false,
    'metinGerekir': false,
    'kisiDurumu': durum,
    'donemHakki': hak,
    'donemdeTamamlanan': yapilan,
    if (durum == 'TAMAMLANDI') 'sonrakiZaman': '2026-12-07T21:00:00Z',
  };

  Future<LiveGamesService> service(Map<String, Object Function(RequestOptions)> routes) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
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
    return LiveGamesService(DioClient(dio: dio, cache: cache, envelope: false), clock: () => DateTime(2026, 12, 7, 10));
  }

  const finish = GameFinish(sessionId: 'word-2026-12-07', durationMs: 60000, moves: 4, summary: 'Günün Kelimesi · 4/6');

  test('katalog her zaman on bir oyun (Bilgi Yarışması yok), puanlı iki oyun önde; yalnız oyun-* kodlu oyun görevleri puan verir', () async {
    final s = await service({
      'GET /buan/gorevler': (_) => [
        gorev('oyun-gunun-kelimesi', tutar: 150),
        gorev('oyun-hafiza', durum: 'TAMAMLANDI', yapilan: 1),
        gorev('oyun-nerede-bu', tur: 'SANS'),
        gorev('gunluk-kitap'),
      ],
    });
    final games = (await s.games()).dataOrNull!;
    expect(games.map((g) => g.id), [
      GameIds.dailyWord,
      GameIds.whereIsIt,
      GameIds.puzzle,
      GameIds.groups,
      GameIds.older,
      GameIds.wordSearch,
      GameIds.target,
      GameIds.sudoku,
      GameIds.speedTap,
      GameIds.mathSprint,
      GameIds.memory,
    ]);
    expect(games.map((g) => g.kind), [
      GameKind.dailyWord,
      GameKind.whereIsIt,
      GameKind.puzzle,
      GameKind.groups,
      GameKind.older,
      GameKind.wordSearch,
      GameKind.target,
      GameKind.sudoku,
      GameKind.speedTap,
      GameKind.mathSprint,
      GameKind.memory,
    ]);
    expect(games.map((g) => g.title), [
      'Günün Kelimesi',
      'Nerede Bu?',
      'Bursa Yapbozu',
      'Dörtlü Bul',
      'Hangisi Daha Eski?',
      'Kelime Avı',
      'Hedef Sayı',
      'Mini Sudoku',
      'Hızlı Parmak',
      'Hızlı Hesap',
      'Hafıza Kartları',
    ]);
    expect(games.skip(2).take(3).every((g) => g.reward == 0 && g.playsPerDay == null), isTrue, reason: 'yeni oyunlar görev yoksa puansız');
    final word = games.first;
    expect((word.kind, word.reward, word.playsPerDay, word.playsLeft), (GameKind.dailyWord, 150, 1, 1));
    final where = games[1];
    expect((where.reward, where.playsPerDay), (0, null), reason: 'SANS türü oyun görevi sayılmaz');
    final memory = games.last;
    expect((memory.reward, memory.playsLeft), (100, 0));
    expect(memory.nextAvailableAt, DateTime.utc(2026, 12, 7, 21));
    expect((await s.tournament()).dataOrNull, isNull);
  });

  test('web OYUN türü (16 Ara): oyun-* kodlu OYUN görevi puan verir, haftada 1; BEYAN geriye uyum için', () async {
    Map<String, dynamic> haftalik(Map<String, dynamic> j) => {...j, 'siklikTuru': 'HAFTADA_N', 'siklikDegeri': 1};
    final s = await service({
      'GET /buan/gorevler': (_) => [
        haftalik(gorev('oyun-gunun-kelimesi', tur: 'OYUN')),
        haftalik(gorev('oyun-nerede-bu', tur: 'oyun', durum: 'TAMAMLANDI', yapilan: 1)),
        gorev('oyun-hafiza', tutar: 15),
        gorev('oyun-bursa-bilgi', tur: 'ANKET'),
        gorev('haftanin-oyunu', tur: 'OYUN'),
      ],
      'POST /buan/gorevler/oyun-gunun-kelimesi/tamamla': (_) => {'tamamlamaId': 't1', 'durum': 'YAZILACAK', 'tutar': 100},
    });
    final games = {for (final g in (await s.games()).dataOrNull!) g.id: g};
    final word = games[GameIds.dailyWord]!;
    expect((word.reward, word.playsPerDay, word.playsLeft, word.period), (100, 1, 1, GamePeriod.week));
    final where = games[GameIds.whereIsIt]!;
    expect((where.reward, where.playsLeft, where.period), (100, 0, GamePeriod.week), reason: 'tür büyük/küçük harf duyarsız');
    expect(where.nextAvailableAt, DateTime.utc(2026, 12, 7, 21));
    expect(games[GameIds.memory]!.reward, 15, reason: 'BEYAN türlü eski oyun görevi de bağlanır');
    expect(games, isNot(contains(GameIds.quiz)), reason: 'Bilgi Yarışması katalogda yok; görevi de oyun sayılmaz');

    final r = (await s.finish(GameIds.dailyWord, finish)).dataOrNull!;
    expect(r, const GameScoreResult(awarded: 100));
    expect(calls.last.path, '/buan/gorevler/oyun-gunun-kelimesi/tamamla');
  });

  test('görevin sıklığı kartın dönemi olur: haftada 1 → hafta (karar 15 Ara), günde 1 → gün', () async {
    final s = await service({
      'GET /buan/gorevler': (_) => [
        {...gorev('oyun-gunun-kelimesi', tutar: 15), 'siklikTuru': 'HAFTADA_N', 'siklikDegeri': 1},
        gorev('oyun-nerede-bu'),
      ],
    });
    final games = {for (final g in (await s.games()).dataOrNull!) g.id: g};
    final word = games[GameIds.dailyWord]!;
    expect((word.reward, word.playsPerDay, word.period), (15, 1, GamePeriod.week));
    expect(games[GameIds.whereIsIt]!.period, GamePeriod.day);
    expect(LiveGamesService.periodOf('N_HAFTADA_BIR', 1), GamePeriod.week);
    expect(LiveGamesService.periodOf('n_haftada_bir', 2), GamePeriod.other, reason: '2 haftada 1 takvim haftası değil');
    expect(LiveGamesService.periodOf('N_GUNDE_BIR', 3), GamePeriod.other);
    expect(LiveGamesService.periodOf('AYDA_N', 4), GamePeriod.month);
    expect(LiveGamesService.periodOf('BIR_KEZ', 1), GamePeriod.other);
    expect(LiveGamesService.periodOf(null, 1), GamePeriod.other);
  });

  test('uygunluk kilidi (yaş) ya da otomatik görev → oyun puansız pratik; "+100 · 0/1 hak" yazmaz', () async {
    final s = await service({
      'GET /buan/gorevler': (_) => [
        gorev('oyun-gunun-kelimesi', durum: 'UYGUN_DEGIL'),
        {...gorev('oyun-hafiza'), 'otomatik': true},
        gorev('oyun-hangisi-daha-eski', durum: 'ONAY_BEKLIYOR'),
        gorev('oyun-nerede-bu', durum: 'TAMAMLANDI', yapilan: 1),
      ],
    });
    final games = {for (final g in (await s.games()).dataOrNull!) g.id: g};
    final word = games[GameIds.dailyWord]!;
    expect((word.reward, word.playsPerDay, word.playsLeft, word.nextAvailableAt), (0, null, 0, null), reason: 'yaşa uygun değil');
    expect((games[GameIds.memory]!.reward, games[GameIds.memory]!.playsPerDay), (0, null), reason: 'tamamla otomatik görevi kabul etmez');
    final older = games[GameIds.older]!;
    expect((older.reward, older.playsLeft), (100, 0), reason: 'onay bekleyen: dönem hakkı kullanıldı, puan yine görünür');
    final where = games[GameIds.whereIsIt]!;
    expect((where.reward, where.playsLeft, where.nextAvailableAt), (100, 0, DateTime.utc(2026, 12, 7, 21)), reason: 'sıklık kilidi');
  });

  test('görev listesi alınamazsa oyunlar puansız görünür', () async {
    final s = await service({'GET /buan/gorevler': (_) => {'status': 500}});
    final games = (await s.games()).dataOrNull!;
    expect(games, hasLength(LiveGamesService.catalog.length));
    expect(games.every((g) => g.reward == 0 && g.playsPerDay == null), isTrue);
  });

  test('bitiş: tamamla ucu metinle; YAZILDI → kazanılan', () async {
    final s = await service({
      'POST /buan/gorevler/oyun-gunun-kelimesi/tamamla': (_) => {'tamamlamaId': 't1', 'durum': 'YAZILDI', 'tutar': 150},
    });
    final r = (await s.finish(GameIds.dailyWord, finish)).dataOrNull!;
    expect(r.awarded, 150);
    expect(calls.single.data, {'metin': 'Günün Kelimesi · 4/6'});
    expect(calls.single.headers['Idempotency-Key'], 'word-2026-12-07');
  });

  test('bitiş hataları: dönem dolu, onay, görev yok, oturum yok', () async {
    Future<GameScoreResult> run(Object body) async {
      final s = await service({'POST /buan/gorevler/oyun-hafiza/tamamla': (_) => body});
      return (await s.finish(GameIds.memory, finish)).dataOrNull!;
    }

    expect((await run({'status': 422, 'kod': 'buan.donem_hakki_doldu'})).alreadyClaimed, isTrue);
    expect((await run({'status': 422, 'kod': 'buan.onay_bekliyor'})).pending, isTrue);
    expect((await run({'durum': 'ONAY_BEKLIYOR', 'tutar': 100})).pending, isTrue);
    expect(await run({'status': 404, 'kod': 'buan.gorev_bulunamadi'}), const GameScoreResult());
    expect(await run({'status': 422, 'kod': 'buan.merkez_hesabi_yok'}), const GameScoreResult());
    final s = await service({'POST /buan/gorevler/oyun-hafiza/tamamla': (_) => {'status': 500}});
    expect(await s.finish(GameIds.memory, finish), isA<Failure<GameScoreResult>>(), reason: 'sunucu hatası → yeniden dene');
  });

  test('bitiş sonucu BU\'AN görevleriyle aynı okunur: YAZILACAK/bilinmeyen → kazanılan, YAZILAMADI → onayda', () async {
    Future<GameScoreResult> run(Map<String, dynamic> body) async {
      final s = await service({'POST /buan/gorevler/oyun-gunun-kelimesi/tamamla': (_) => body});
      return (await s.finish(GameIds.dailyWord, finish)).dataOrNull!;
    }

    expect(await run({'durum': 'YAZILACAK', 'tutar': 150}), const GameScoreResult(awarded: 150));
    expect(await run({'durum': 'YAZILAMADI', 'tutar': 150}), const GameScoreResult(pending: true), reason: 'panelden yeniden denenir');
    expect(await run({'durum': 'ONAY_BEKLIYOR', 'tutar': 150}), const GameScoreResult(pending: true));
    expect(await run({'durum': 'YENI_BIR_DURUM', 'tutar': 150}), const GameScoreResult(awarded: 150), reason: 'boş sonuca düşmez');
  });

  group('Günün Turu puanı', () {
    const daily = 'oyun-gunun-turu', weekly = 'oyun-haftalik-tur';

    Future<TourRewardRules> rulesOf(List<Map<String, dynamic>> rows) async {
      final s = await service({'GET /buan/gorevler': (_) => rows});
      return (await s.tourRules()).dataOrNull!;
    }

    test('kurallar tur görevlerinden: tutar, dönem hakkı, yenilenme; OYUN ve geriye uyum BEYAN', () async {
      final r = await rulesOf([
        gorev(daily, tutar: 15, tur: 'OYUN'),
        {...gorev(weekly, tutar: 95, durum: 'TAMAMLANDI', yapilan: 1), 'siklikTuru': 'HAFTADA_N'},
        gorev('oyun-gunun-kelimesi', tur: 'OYUN'),
      ]);
      expect(r.daily, const TourRewardRule(amount: 15));
      expect(r.weekly, TourRewardRule(amount: 95, available: false, nextAvailableAt: DateTime.utc(2026, 12, 7, 21)), reason: 'BEYAN, hak dolu');
      expect(r.any, isTrue);
    });

    test('onay bekleyen: hak yok; yaş kilidi, otomatik görev, başka tür ya da tutar 0 → kural yok', () async {
      expect((await rulesOf([gorev(daily, tur: 'OYUN', durum: 'ONAY_BEKLIYOR')])).daily!.available, isFalse);
      expect(await rulesOf([gorev(daily, tur: 'OYUN', durum: 'UYGUN_DEGIL')]), TourRewardRules.none);
      expect(await rulesOf([{...gorev(daily, tur: 'OYUN'), 'otomatik': true}]), TourRewardRules.none);
      expect(await rulesOf([gorev(daily, tur: 'SANS'), gorev(weekly, tur: 'OYUN', tutar: 0)]), TourRewardRules.none);
      expect(await rulesOf([gorev('oyun-gunun-kelimesi', tur: 'OYUN')]), TourRewardRules.none, reason: 'tur görevi yok');
    });

    test('liste alınamazsa hata (eldeki kurallar kalır); oyunlar yine puansız gelir', () async {
      final s = await service({'GET /buan/gorevler': (_) => {'status': 500}});
      expect(await s.tourRules(), isA<Failure<TourRewardRules>>());
      expect((await s.games()).dataOrNull, hasLength(LiveGamesService.catalog.length));
    });

    test('Oyunlar sayfası açılışı: oyunlar ve kurallar aynı anda istenince buan/gorevler bir kez iner', () async {
      final s = await service({
        'GET /buan/gorevler': (_) => [gorev(daily, tutar: 15, tur: 'OYUN'), gorev('oyun-gunun-kelimesi', tur: 'OYUN')],
      });
      final (games, rules) = await (s.games(), s.tourRules()).wait;
      expect(calls.where((c) => c.path == '/buan/gorevler'), hasLength(1));
      expect(rules.dataOrNull!.daily!.amount, 15);
      final list = games.dataOrNull!;
      expect((list.length, list.first.reward), (LiveGamesService.catalog.length, 100), reason: 'tur görevi oyun kartı olmaz');
    });

    test('puan isteği: tur görevinin tamamla ucu, dönemin anahtarı ve özet', () async {
      final s = await service({'POST /buan/gorevler/$daily/tamamla': (_) => {'tamamlamaId': 't1', 'durum': 'YAZILDI', 'tutar': 15}});
      final r = await s.claimTour(TourRewardKind.daily, key: 'tour-2026-12-07', summary: 'Günün Turu · 3/3');
      expect(r.dataOrNull, const GameScoreResult(awarded: 15));
      expect(calls.single.method, 'POST');
      expect(calls.single.path, '/buan/gorevler/$daily/tamamla');
      expect(calls.single.headers['Idempotency-Key'], 'tour-2026-12-07');
      expect(calls.single.data, {'metin': 'Günün Turu · 3/3'});
    });

    test('puan isteğinin hataları oyun bitişi gibi: hak dolu, onay, görev yok, yaş, oturum yok; sunucu hatası yeniden denenir', () async {
      Future<ApiResult<GameScoreResult>> run(Object body) async {
        final s = await service({'POST /buan/gorevler/$weekly/tamamla': (_) => body});
        return s.claimTour(TourRewardKind.weekly, key: 'tour-week-2026-12-07');
      }

      expect((await run({'status': 422, 'kod': 'buan.donem_hakki_doldu'})).dataOrNull, const GameScoreResult(alreadyClaimed: true));
      expect(calls.single.data, isEmpty, reason: 'özet yoksa metin yok');
      expect((await run({'status': 422, 'kod': 'buan.onay_bekliyor'})).dataOrNull, const GameScoreResult(pending: true));
      expect((await run({'durum': 'ONAY_BEKLIYOR', 'tutar': 95})).dataOrNull, const GameScoreResult(pending: true));
      expect((await run({'status': 404, 'kod': 'buan.gorev_bulunamadi'})).dataOrNull, const GameScoreResult());
      expect((await run({'status': 422, 'kod': 'buan.yas_uygun_degil'})).dataOrNull, const GameScoreResult());
      expect((await run({'status': 422, 'kod': 'buan.puan_kapali'})).dataOrNull, const GameScoreResult());
      expect((await run({'status': 401, 'kod': 'yetki'})).dataOrNull, const GameScoreResult(signInRequired: true));
      expect(await run({'status': 500}), isA<Failure<GameScoreResult>>());
    });
  });

  group('Oyun ayarları (panel: aç/kapat, doğru eşiği)', () {
    test('kod oyun kimliğine çevrilir: aktif, eşik; eşik sayı değilse ya da null ise varsayılan; bilinmeyen kod yok sayılır', () async {
      final s = await service({
        'GET /oyunlar/ayarlar': (_) => {
          'oyunlar': [
            {'kod': 'gunun-kelimesi', 'aktif': true, 'esik': 4},
            {'kod': 'dortlu-bul', 'aktif': false, 'esik': 1},
            {'kod': 'kelime-avi', 'aktif': true, 'esik': '3'},
            {'kod': 'nerede-bu', 'aktif': true, 'esik': 75.0},
            {'kod': 'hizli-parmak', 'aktif': false, 'esik': null},
            {'kod': 'hafiza', 'esik': 9},
            {'kod': 'yeni-oyun', 'aktif': false, 'esik': 3},
            {'kod': '', 'aktif': false},
            {'aktif': false},
            'bozuk',
          ],
        },
      });
      final r = await s.gameSettings();
      expect(calls.single.path, '/oyunlar/ayarlar');
      final settings = r.dataOrNull!;
      expect(settings.items.map((i) => i.gameId).toSet(), {
        GameIds.dailyWord,
        GameIds.groups,
        GameIds.wordSearch,
        GameIds.whereIsIt,
        GameIds.speedTap,
        GameIds.memory,
      }, reason: 'yeni-oyun, boş kod ve bozuk öğe yok sayılır');
      expect(settings.enabledOf(GameIds.dailyWord), isTrue);
      expect(settings.thresholdOf(GameIds.dailyWord), 4);
      expect((settings.enabledOf(GameIds.groups), settings.thresholdOf(GameIds.groups)), (false, 1));
      expect(settings.thresholdOf(GameIds.wordSearch), 2, reason: '"3" metin: varsayılan');
      expect(settings.thresholdOf(GameIds.whereIsIt), 75);
      expect((settings.enabledOf(GameIds.speedTap), settings.thresholdOf(GameIds.speedTap)), (false, null), reason: 'rekor oyunu eşiksiz');
      expect(settings.enabledOf(GameIds.memory), isTrue, reason: 'aktif yoksa açık');
      expect(settings.enabledOf(GameIds.puzzle), isTrue, reason: 'listede olmayan oyun açık');
      expect(settings.thresholdOf(GameIds.puzzle), 300, reason: 'listede olmayan oyun varsayılan eşik');
      expect(settings.enabledOf('game-yeni-oyun'), isTrue);
    });

    test('çıplak liste de okunur; boş ya da beklenmedik yanıt → hiç ayar yok', () {
      expect(
        LiveGamesService.settingsOf([
          {'kod': 'mini-sudoku', 'aktif': false},
        ]).enabledOf(GameIds.sudoku),
        isFalse,
      );
      expect(LiveGamesService.settingsOf({'oyunlar': <Object?>[]}), GameSettings.none);
      expect(LiveGamesService.settingsOf({'oyunlar': null}), GameSettings.none);
      expect(LiveGamesService.settingsOf(null), GameSettings.none);
      expect(LiveGamesService.settingsOf('metin'), GameSettings.none);
    });

    test('uç yoksa (404, eski sunucu) sessizce hiç ayar yok: her oyun açık, eşikler varsayılan', () async {
      final s = await service({});
      final r = await s.gameSettings();
      expect(r, isA<Success<GameSettings>>());
      expect(r.dataOrNull, GameSettings.none);
    });

    test('sunucu hatası → Failure, önbellekteki son ayar cached\'te (Oyunlar sayfası onu kullanır)', () async {
      var mode = 'ok';
      final s = await service({
        'GET /oyunlar/ayarlar': (_) => switch (mode) {
          'ok' => {
            'oyunlar': [
              {'kod': 'hedef-sayi', 'aktif': false},
            ],
          },
          _ => {'status': 500},
        },
      });
      final first = await s.gameSettings();
      expect(first.dataOrNull!.enabledOf(GameIds.target), isFalse);
      await pumpEventQueue();

      mode = 'hata';
      final failed = await s.gameSettings();
      expect(failed, isA<Failure<GameSettings>>());
      expect((failed as Failure<GameSettings>).cached!.enabledOf(GameIds.target), isFalse);
    });

    test('ilk açılışta sunucu hatası: Failure, önbellek yok', () async {
      final s = await service({'GET /oyunlar/ayarlar': (_) => {'status': 500}});
      final r = await s.gameSettings();
      expect(r, isA<Failure<GameSettings>>());
      expect((r as Failure<GameSettings>).cached, isNull);
    });
  });

  test('depo: misafir ve başarısız oyunda istek yok', () async {
    final s = await service({});
    var guest = true;
    final repo = GamesRepositoryImpl(s, isGuest: () => guest);
    expect((await repo.finish(GameIds.quiz, finish)).dataOrNull!.signInRequired, isTrue);
    guest = false;
    expect((await repo.finish(GameIds.quiz, finish.copyWith(success: false))).dataOrNull, const GameScoreResult());
    expect(calls, isEmpty);
  });

  test('Nerede Bu? turları: koordinatlı tesisler, görselliler önce, en çok 3, aynı gün aynı', () async {
    Map<String, dynamic> tesis(String slug, {bool coords = true, bool image = false}) => {
      'slug': slug,
      'ad': 'Tesis $slug',
      'adres': 'Nilüfer / Bursa',
      if (coords) ...{'enlem': 40.2, 'boylam': 29.0},
      'gorseller': [if (image) 'https://genclik.bursa.bel.tr/depo/tesis/$slug.jpg'],
    };
    final s = await service({
      'GET /tesisler': (_) => {
        'kayitlar': [tesis('a'), tesis('b', image: true), tesis('c', coords: false, image: true), tesis('d'), tesis('e', image: true)],
      },
    });
    final rounds = (await s.whereRounds()).dataOrNull!;
    expect(rounds, hasLength(3));
    expect(rounds.map((r) => r.id), isNot(contains('c')));
    expect(rounds.take(2).every((r) => r.imageUrl != null), isTrue);
    expect(rounds.first.title, startsWith('Tesis '));
    final again = LiveGamesService.pickRounds(
      [tesis('a'), tesis('b', image: true), tesis('d'), tesis('e', image: true)],
      day: DateTime(2026, 12, 7, 23),
    );
    expect(again.map((r) => r.id), rounds.map((r) => r.id));
  });

  test('canlı tesis listesi yalnız kapak döndürür: Yapboz ve Nerede Bu? kapağı kullanır, galeri varsa önce o', () {
    // Canlı `GET tesisler` öğesi (17 Ara): `gorseller` yok, `kapak: {medyaId, alt}` var.
    Map<String, dynamic> liste(String slug, {String? medyaId}) => {
      'id': 'id-$slug',
      'slug': slug,
      'ad': 'Tesis $slug',
      'enlem': 40.2,
      'boylam': 29.0,
      if (medyaId != null) 'kapak': {'medyaId': medyaId, 'alt': 'Tesis $slug fotoğraf 1'},
    };
    final rows = [liste('a', medyaId: 'm-a'), liste('b', medyaId: 'm-b'), liste('c')];
    expect(LiveGamesService.photoOf(rows[0]), endsWith('/medya/m-a/icerik?boy=1600'));
    expect(LiveGamesService.photoOf(rows[2]), isNull);
    expect(LiveGamesService.photoOf({...rows[0], 'gorseller': ['https://genclik.bursa.bel.tr/depo/tesis/a.jpg']}), 'https://genclik.bursa.bel.tr/depo/tesis/a.jpg');
    final day = DateTime(2026, 12, 17);
    expect(LiveGamesService.pickPuzzlePhotos(rows, day: day).map((p) => p.id).toSet(), {'a', 'b'});
    final rounds = LiveGamesService.pickRounds(rows, day: day);
    expect(rounds.where((r) => r.imageUrl != null).map((r) => r.id).toSet(), {'a', 'b'});
  });

  group('Bursa Yapbozu fotoğrafları', () {
    Map<String, dynamic> tesis(String slug, {bool coords = true, bool image = true, String? ad}) => {
      'slug': slug,
      'ad': ad ?? 'Tesis $slug',
      if (coords) ...{'enlem': 40.2, 'boylam': 29.0},
      'gorseller': [if (image) 'https://genclik.bursa.bel.tr/depo/tesis/$slug.jpg'],
    };
    // Koordinatlı görselli a–d (Nerede Bu? bunlardan 3'ünü seçer), koordinatsız görselli e–f; g görselsiz, h/i adsız.
    final rows = [
      tesis('a'),
      tesis('b'),
      tesis('c'),
      tesis('d'),
      tesis('e', coords: false),
      tesis('f', coords: false),
      tesis('g', image: false),
      tesis('h', coords: false, ad: '  '),
      {...tesis('i', coords: false)}..remove('ad'),
    ];
    final day = DateTime(2026, 12, 7, 10);

    test('yalnız görselli ve adlı tesisler, en çok 5; günün Nerede Bu? yerleri sonda', () {
      final photos = LiveGamesService.pickPuzzlePhotos(rows, day: day);
      expect(photos, hasLength(LiveGamesService.puzzlePhotoCount));
      expect(photos.map((p) => p.id), everyElement(isIn(['a', 'b', 'c', 'd', 'e', 'f'])));
      expect(photos.every((p) => p.imageUrl.endsWith('/${p.id}.jpg') && p.title == 'Tesis ${p.id}'), isTrue);
      expect(photos.map((p) => p.id).toSet(), hasLength(5), reason: 'tekrar yok');

      final where = {for (final r in LiveGamesService.pickRounds(rows, day: day)) r.id};
      expect(where, hasLength(3));
      // 6 adaydan 3'ü Nerede Bu? turu: önce diğer 3, sonra turlardan 2'si.
      expect(photos.take(3).map((p) => p.id), everyElement(isNot(isIn(where))));
      expect(photos.skip(3).map((p) => p.id), everyElement(isIn(where)));
    });

    test('herkese aynı gün aynı sıra; gün değişince sıra değişir', () {
      List<String> ids(DateTime d) => [for (final p in LiveGamesService.pickPuzzlePhotos(rows, day: d)) p.id];
      expect(ids(DateTime(2026, 12, 7, 23, 59)), ids(DateTime(2026, 12, 7)));
      final week = {for (var i = 0; i < 7; i++) ids(DateTime(day.year, day.month, day.day + i)).join()};
      expect(week.length, greaterThan(1));
    });

    test('görselli tesis yoksa boş (oyun uygulamadaki çizimle oynanır)', () {
      expect(LiveGamesService.pickPuzzlePhotos([tesis('a', image: false), tesis('b', ad: '')], day: day), isEmpty);
      expect(LiveGamesService.pickPuzzlePhotos(const [], day: day), isEmpty);
    });

    test('servis: tesis listesinden, Nerede Bu? ile aynı istek', () async {
      final s = await service({
        'GET /tesisler': (_) => {'kayitlar': rows},
      });
      final photos = (await s.puzzlePhotos()).dataOrNull!;
      expect(photos.map((p) => p.id), LiveGamesService.pickPuzzlePhotos(rows, day: day).map((p) => p.id));
      expect(calls.single.queryParameters, {'sayfa': 1, 'boyut': 100});
    });
  });

  test('BU\'AN listesindeki oyun görevi oyuna yönlenir', () {
    expect(GameIds.taskCodeOf(GameIds.whereIsIt), 'oyun-nerede-bu');
    expect(gameRouteForTask(Routes.task('oyun-gunun-kelimesi')), GameRoutes.dailyWord);
    expect(gameRouteForTask(Routes.task('oyun-bursa-yapbozu')), GameRoutes.puzzle);
    expect(gameRouteForTask(Routes.task('oyun-dortlu-bul')), GameRoutes.groups);
    expect(gameRouteForTask(Routes.task('oyun-hangisi-daha-eski')), GameRoutes.older);
    expect(gameRouteForTask(Routes.task('oyun-hafiza')), GameRoutes.memory);
    expect(gameRouteForTask(Routes.task('oyun-bilinmeyen')), Routes.games, reason: 'ekranı olmayan oyun → Oyunlar listesi');
    expect(gameRouteForTask(Routes.task('gunluk-kitap')), isNull);
    expect(gameRouteForTask(Routes.games), isNull);
  });

  test('Bilgi yarışması: havuzdan adet ve dil ile ister, bozuk soruyu atlar', () async {
    final s = await service({
      'GET /icerik/bilgi-yarismasi/sorular': (_) => [
        {
          'id': 'a1',
          'soru': 'Uludağ hangi ildedir?',
          'secenekler': ['Bursa', 'Bolu', 'Kars', 'Muş'],
          'dogruSecenek': 0,
          'aciklama': 'Bursa’dadır.',
        },
        {
          'id': 'a2',
          'soru': 'Eksik',
          'secenekler': ['a', 'b'],
          'dogruSecenek': 0,
        },
        {
          'id': 'a3',
          'soru': 'Sınır dışı',
          'secenekler': ['a', 'b', 'c', 'd'],
          'dogruSecenek': 4,
        },
      ],
    });
    final r = await s.quizQuestions(count: 10, language: 'en');
    final list = r.dataOrNull!;
    expect(list, hasLength(1));
    expect(list.single.id, 'a1');
    expect(list.single.correct, 0);
    expect(list.single.options(en: true), ['Bursa', 'Bolu', 'Kars', 'Muş']);
    expect(list.single.info(en: false), 'Bursa’dadır.');
    expect(calls.single.queryParameters, {'adet': 10, 'dil': 'en'});
  });

  test('Bilgi yarışması: D3 yanıtı (doğru şık yok) cihazda denetlenemez → soru atlanır', () async {
    final s = await service({
      'GET /icerik/bilgi-yarismasi/sorular': (_) => [
        {
          'id': 'd3',
          'soru': "Bursa'nın plaka kodu kaçtır?",
          'secenekler': ['16', '06', '34', '35'],
          'kategori': 'BURSA',
          'zorluk': 'KOLAY',
        },
      ],
    });
    expect((await s.quizQuestions(count: 10, language: 'tr')).dataOrNull, isEmpty);
  });

  test('Bilgi yarışması: sayfalı zarf da okunur', () async {
    final s = await service({
      'GET /icerik/bilgi-yarismasi/sorular': (_) => {
        'kayitlar': [
          {
            'id': 'b1',
            'soru': 'S?',
            'secenekler': ['a', 'b', 'c', 'd'],
            'dogruSecenek': 3,
          },
        ],
      },
    });
    expect((await s.quizQuestions(count: 10, language: 'tr')).dataOrNull!.single.correct, 3);
  });
}
