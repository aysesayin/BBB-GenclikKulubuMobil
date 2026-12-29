import 'dart:math' as math;

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/locale_controller.dart';
import '../../models/buan/buan_task.dart';
import '../../models/games/game.dart';
import '../../models/games/game_settings.dart';
import '../../models/games/quiz_tour.dart';
import '../../models/games/tour_reward.dart';
import '../games_service.dart';
import 'mappers/buan_mappers.dart';
import 'mappers/place_mappers.dart';

/// Canlı Oyunlar. Canlı API'de oyun ucu yok: oyunlar cihazda oynanır, katalog uygulamayla gelir.
///
/// Puan BU'AN **Oyun** görevinden gelir (web `GorevTuru.OYUN`, 16 Ara; sözleşme web `docs/entegrasyon/mobil-buan.md` §7):
/// panelde kodu `oyun-<ad>` olan OYUN görevi (onaysız, metinsiz, yalnız uygulamada; karar 15 Ara: yalnız Günün Kelimesi
/// ve Nerede Bu?, haftada 1) açılınca oyun kartında tutarı ve hakkı görünür; oyun başarıyla bitince
/// `POST buan/gorevler/{kod}/tamamla {metin: özet}` çağrılır (OYUN'da sunucu özeti yok sayar). Görev yoksa ya da tür
/// kapalıysa oyun puansız oynanır. Eski plan olan `oyun-<ad>` kodlu **BEYAN** görevi geriye uyum için kabul edilir
/// (web Genel Beyan'ı 10 Ara'da kaldırdı, canlıda gelmez). Sonuç sunucuda doğrulanamaz; kötüye kullanım görevin dönem
/// hakkı ve tavanlarıyla sınırlıdır.
///
/// Günün Turu puanı (karar 17 Ara) aynı yoldan: `oyun-gunun-turu` (günlük) ve `oyun-haftalik-tur` (haftalık bonus)
/// görevleri ([tourRules], [claimTour]).
class LiveGamesService extends GamesService {
  LiveGamesService(super.live, {DateTime Function()? clock}) : _live = live, _clock = clock ?? DateTime.now;

  final DioClient _live;
  final DateTime Function() _clock;

  /// Cihaz içi katalog (sıra = ekrandaki sıra). Başlık/açıklama arayüzde kimliğe göre yerelleştirilir.
  static const catalog = <Game>[
    Game(
      id: GameIds.dailyWord,
      title: 'Günün Kelimesi',
      description: 'Bursa’dan 5 harfli kelimeyi 6 tahminde bul.',
      kind: GameKind.dailyWord,
    ),
    Game(id: GameIds.whereIsIt, title: 'Nerede Bu?', description: 'Fotoğraftaki yeri haritada işaretle.', kind: GameKind.whereIsIt),
    Game(id: GameIds.puzzle, title: 'Bursa Yapbozu', description: 'Günün Bursa fotoğrafını parçaları yer değiştirerek tamamla.', kind: GameKind.puzzle),
    Game(id: GameIds.groups, title: 'Dörtlü Bul', description: '16 kelimeyi dörder dörder grupla. 4 hata hakkın var.', kind: GameKind.groups),
    Game(id: GameIds.older, title: 'Hangisi Daha Eski?', description: 'İki Bursa yapısından eskisini seç, serini uzat.', kind: GameKind.older),
    Game(id: GameIds.wordSearch, title: 'Kelime Avı', description: 'Harf ızgarasında günün temasındaki kelimeleri bul.', kind: GameKind.wordSearch),
    Game(id: GameIds.target, title: 'Hedef Sayı', description: 'Altı sayı ve dört işlemle günün hedefine ulaş.', kind: GameKind.target),
    Game(id: GameIds.sudoku, title: 'Mini Sudoku', description: '6×6 ızgarayı her satır, sütun ve kutuda 1–6 olacak şekilde doldur.', kind: GameKind.sudoku),
    Game(id: GameIds.speedTap, title: 'Hızlı Parmak', description: '1’den 25’e sırayla dokun, rekorunu kır.', kind: GameKind.speedTap),
    Game(id: GameIds.mathSprint, title: 'Hızlı Hesap', description: '60 saniyede olabildiğince çok işlem çöz.', kind: GameKind.mathSprint),
    Game(id: GameIds.merge2048, title: '2048', description: 'Aynı sayıları birleştir, 2048’e ulaş.', kind: GameKind.merge2048),
    Game(id: GameIds.chess, title: 'Satranç', description: 'Telefona karşı ya da bir arkadaşınla aynı telefonda oyna.', kind: GameKind.chess),
    Game(id: GameIds.memory, title: 'Hafıza Kartları', description: 'Bursa simgelerini eşleştir: Koza, Kılıç Kalkan, Karagöz…', kind: GameKind.memory),
  ];

  /// "Nerede Bu?" bir oyunda en çok bu kadar tur.
  static const whereRoundCount = 3;

  /// Liste alınamazsa oyunlar puansız görünür, yine oynanır.
  @override
  Future<ApiResult<List<Game>>> games() async {
    final tasks = (await _gameTasks()).dataOrNull ?? const <String, Map<String, dynamic>>{};
    return Success([for (final g in catalog) _withTask(g, tasks[GameIds.taskCodeOf(g.id)])]);
  }

  /// Günün Turu puan kuralları: `oyun-gunun-turu` ve `oyun-haftalik-tur` görevleri ([tourRuleOf]). Görev yoksa kural
  /// yok (tur puansız); liste alınamazsa hata (eldeki kurallar kalır, sonra yeniden istenir).
  @override
  Future<ApiResult<TourRewardRules>> tourRules() async => (await _gameTasks()).map(
    (tasks) => TourRewardRules(
      daily: tourRuleOf(tasks[TourRewardKind.daily.taskCode]),
      weekly: tourRuleOf(tasks[TourRewardKind.weekly.taskCode]),
    ),
  );

  /// Oyun puanı görevinin türleri: `OYUN` (web 16 Ara) ve geriye uyum için `BEYAN`.
  static const taskTypes = {'OYUN', BuanMappers.declareType};

  /// Oyun görevleri (`oyun-*`, tür [taskTypes]; tur görevleri de) koduna göre. Oyunlar sayfası [games] ile [tourRules]'u
  /// aynı anda ister: [DioClient] eş zamanlı aynı GET'i birleştirir, `buan/gorevler` bir kez iner.
  Future<ApiResult<Map<String, Map<String, dynamic>>>> _gameTasks() async {
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    return r.map(
      (rows) => {
        for (final j in rows)
          if (GameIds.gameIdOfTask('${j['kod']}') != null && taskTypes.contains('${j['tur']}'.toUpperCase())) '${j['kod']}': j,
      },
    );
  }

  /// Görev ve bu dönemin hakkı. Kişi göreve uygun değilse (yaş: `UYGUN_DEGIL`) ya da görev olayla tamamlanıyorsa
  /// `tamamla` puan vermez (`buan.yas_uygun_degil` / `buan.otomatik_gorev`): null, oyun ve tur puansız. Bursa Hesabı bağı
  /// ve puan kapısı listede görünmez; onlar yalnız tamamlamada anlaşılır (puansız sonuç).
  static ({BuanTask task, int quota, int left})? _taskState(Map<String, dynamic> j) {
    final t = BuanMappers.task(j);
    if (t.lock == BuanTaskLock.age || t.automatic) return null;
    final quota = (j['donemHakki'] as num?)?.toInt() ?? 1;
    final used = (j['donemdeTamamlanan'] as num?)?.toInt() ?? 0;
    return (task: t, quota: quota, left: t.status == BuanTaskStatus.available ? math.max(0, quota - used) : 0);
  }

  /// Puansız görev oyunu pratik bırakır: "+100 · 0/1 hak" yazmaz.
  static Game _withTask(Game g, Map<String, dynamic>? j) {
    if (j == null) return g;
    final s = _taskState(j);
    if (s == null) return g;
    return g.copyWith(
      reward: s.task.points,
      playsPerDay: s.quota,
      playsLeft: s.left,
      period: periodOf(j['siklikTuru'], (j['siklikDegeri'] as num?)?.toInt() ?? 1),
      nextAvailableAt: s.task.availableAt,
    );
  }

  /// Tur puanı kuralı: tutar görevin puanı, hak bu dönemde kalan hak (başka cihazda alındıysa yok), yenilenme
  /// `sonrakiZaman`. Görev yoksa, puansızsa ([_taskState]) ya da tutarı 0 ise null: tur puansız oynanır.
  static TourRewardRule? tourRuleOf(Map<String, dynamic>? j) {
    final s = j == null ? null : _taskState(j);
    if (s == null || s.task.points <= 0) return null;
    return TourRewardRule(amount: s.task.points, available: s.left > 0, nextAvailableAt: s.task.availableAt);
  }

  /// Görev sıklığı → kartın dönemi: "Günde 1" gün, "Haftada N" ve "Haftada 1" hafta, "Ayda N" ay; "3 günde 1",
  /// "2 haftada 1", "1 kez" ya da bilinmeyen [GamePeriod.other] (kartta dönemsiz "1/1 hak").
  static GamePeriod periodOf(Object? kind, int n) => switch ('${kind ?? ''}'.toUpperCase()) {
    'N_GUNDE_BIR' when n <= 1 => GamePeriod.day,
    'HAFTADA_N' => GamePeriod.week,
    'N_HAFTADA_BIR' when n <= 1 => GamePeriod.week,
    'AYDA_N' => GamePeriod.month,
    _ => GamePeriod.other,
  };

  /// Canlıda turnuva yok.
  @override
  Future<ApiResult<Tournament?>> tournament() async => const Success(null);

  // ── Panelin oyun ayarları (karar 17 Ara) ──────────────────────────────────────────────────────────────────────

  /// `GET oyunlar/ayarlar` (anonim; web `docs/entegrasyon/mobil-oyunlar.md`). Yol sabiti burada: [LiveEndpoints]
  /// başka işlerle ortak.
  static const settingsPath = '/oyunlar/ayarlar';

  static const _settingsCacheKey = 'games.settings';

  /// Oyun aç/kapat ve "doğru" eşikleri ([settingsOf]). Uç yoksa (404, eski sunucu) sessizce [GameSettings.none]: her
  /// oyun açık, eşikler varsayılan. Ağ hatasında önbellekteki son yanıt döner; başka hata [Failure], varsa son yanıt
  /// `cached`'te (Oyunlar sayfası eldeki ayarı bırakır).
  @override
  Future<ApiResult<GameSettings>> gameSettings() async {
    final r = await _live.get(settingsPath, parse: settingsOf, cacheKey: _settingsCacheKey);
    return switch (r) {
      Failure(error: NotFoundException()) => const Success(GameSettings.none),
      Failure(:final error) => Failure(error, cached: _live.cached(_settingsCacheKey, parse: settingsOf)),
      Success() => r,
    };
  }

  /// Ayarın tanındığı oyunlar: cihazdaki katalog. Bilinmeyen `kod` (uygulamada olmayan, ileride eklenecek oyun) yok sayılır.
  static final _knownGameIds = {for (final g in catalog) g.id};

  /// `{"oyunlar": [{"kod": "gunun-kelimesi", "aktif": true, "esik": 6}, …]}` (çıplak liste de okunur). `aktif` yalnız
  /// `false` ise kapalı; `esik` sayı değilse null (varsayılan eşik). Listede olmayan oyun açık, eşiği varsayılan.
  static GameSettings settingsOf(Object? d) {
    final list = d is Map ? d['oyunlar'] : d;
    return GameSettings.of([
      for (final j in list is List ? list : const <Object?>[])
        if (j is Map)
          if ('${j['kod'] ?? ''}'.trim() case final code when code.isNotEmpty && _knownGameIds.contains(GameSettings.gameIdOf(code)))
            GameSetting(
              gameId: GameSettings.gameIdOf(code),
              enabled: j['aktif'] != false,
              threshold: switch (j['esik']) {
                final num n => n.toInt(),
                _ => null,
              },
            ),
    ]);
  }

  @override
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish f) => _complete(GameIds.taskCodeOf(gameId), key: f.sessionId, summary: f.summary);

  /// Günün Turu puanı: tur görevini tamamlar; sonuç ve hatalar oyun bitişiyle aynı okunur ([_complete]).
  @override
  Future<ApiResult<GameScoreResult>> claimTour(TourRewardKind kind, {required String key, String? summary}) =>
      _complete(kind.taskCode, key: key, summary: summary);

  /// `POST buan/gorevler/{kod}/tamamla {metin: özet}` ([key] `Idempotency-Key`; OYUN'da sunucu metni yok sayar).
  /// Puan vermeyen durumlar puansız sonuçtur; yalnız ağ/sunucu hatası [Failure] (yeniden denenir).
  Future<ApiResult<GameScoreResult>> _complete(String code, {required String key, String? summary}) async {
    final r = await _live.post(
      LiveEndpoints.buanTaskComplete(code),
      body: {if (summary != null && summary.isNotEmpty) 'metin': summary.length > 200 ? summary.substring(0, 200) : summary},
      parse: Json.map,
      headers: {'Idempotency-Key': key},
    );
    return switch (r) {
      Success(:final data) => Success(_result(data)),
      Failure(:final error) => switch (error) {
        // Görev tanımlı değil / yayında değil → puansız oyun.
        NotFoundException() => const Success(GameScoreResult()),
        ValidationException(code: 'buan.donem_hakki_doldu') => const Success(GameScoreResult(alreadyClaimed: true)),
        ValidationException(code: 'buan.onay_bekliyor') => const Success(GameScoreResult(pending: true)),
        // Yaş, Bursa Hesabı bağı, puan kapısı: oyun yine sayılır, puan yok.
        ValidationException(code: 'buan.yas_uygun_degil' || 'buan.merkez_hesabi_yok' || 'buan.puan_kapali' || 'buan.otomatik_gorev') =>
          const Success(GameScoreResult()),
        UnauthorizedException() => const Success(GameScoreResult(signInRequired: true)),
        _ => Failure(error),
      },
    };
  }

  /// `GorevTamamlamaSonucu`, BU'AN görevleriyle aynı okunur ([BuanMappers.completeResult]): YAZILDI/YAZILACAK ve
  /// bilinmeyen (sonradan eklenen) durum → kazanıldı (tutar); ONAY_BEKLIYOR ve merkezin reddettiği YAZILAMADI (panelden
  /// yeniden denenir) → onayda. Hiçbir durum sessizce boş sonuca düşmez: Günün Kelimesi sonucu güne kaydeder, yanlış boş
  /// sonuç bir daha denenmez.
  static GameScoreResult _result(Map<String, dynamic> j) {
    final r = BuanMappers.completeResult(j);
    return r.status == BuanTaskStatus.done ? GameScoreResult(awarded: r.awarded ?? 0) : const GameScoreResult(pending: true);
  }

  /// Bilgi yarışması turu: `POST icerik/bilgi-yarismasi/tur {adet, dil}` (anonim; oturum varsa tur kişiye bağlanır,
  /// karar 2026-12-20). Kategori gönderilmez: oyun bütün kategorilerden oynanır. Hatalar ProblemDetails `kod`'uyla:
  /// 429 `icerik.bilgi_yarismasi_tur_siniri` (günlük tur) / `rate_limit.asildi` (Retry-After), 503
  /// `icerik.bilgi_yarismasi_kapali` (havuz boş ya da cache yok). Cache yok, her tur yeni sorular.
  @override
  Future<ApiResult<QuizTour>> startQuizTour({required int count, required String language}) => _live.post(
    LiveEndpoints.quizTour,
    body: {'adet': count, 'dil': LocaleController.trOrEn(language)},
    parse: (d) => QuizTour.fromLive(Json.map(d)),
  );

  /// Şık denetimi: `POST …/tur/denetim {turId, soruId, sikId}` → doğru mu, doğru şık, açıklama. Aynı şıkla yeniden
  /// gönderim ilk sonucu döner (yeniden deneme güvenli); başka şıkla 409 `…_zaten_denetlendi`, tur yok 404
  /// `…_tur_yok`, süre bitti 422 `…_tur_bitti`.
  @override
  Future<ApiResult<QuizCheck>> checkQuizAnswer({required String tourId, required String questionId, required String optionId}) =>
      _live.post(
        LiveEndpoints.quizTourCheck,
        body: {'turId': tourId, 'soruId': questionId, 'sikId': optionId},
        parse: (d) => QuizCheck.fromLive(Json.map(d)),
      );

  /// Turlar: koordinatı olan tesisler (`GET tesisler`); görseli olan önce. Herkese aynı gün aynı turlar.
  @override
  Future<ApiResult<List<WhereRound>>> whereRounds() async {
    final r = await _live.get(LiveEndpoints.facilities, query: const {'sayfa': 1, 'boyut': 100}, parse: _rows, cacheKey: 'games.whereRounds');
    return r.map((rows) => pickRounds(rows, day: _clock()));
  }

  static List<Map<String, dynamic>> _rows(Object? d) {
    final list = d is Map ? (d['kayitlar'] ?? d['items']) : d;
    return [
      for (final j in (list as List?) ?? const <Object?>[])
        if (j is Map) j.cast<String, dynamic>(),
    ];
  }

  /// Bursa Yapbozu fotoğrafları: görselli tesisler (Nerede Bu? ile aynı liste, aynı önbellek).
  @override
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos() async {
    final r = await _live.get(LiveEndpoints.facilities, query: const {'sayfa': 1, 'boyut': 100}, parse: _rows, cacheKey: 'games.whereRounds');
    return r.map((rows) => pickPuzzlePhotos(rows, day: _clock()));
  }

  /// Tesisin oyun fotoğrafı: galeri (`gorseller`, detay yanıtı) yoksa liste kapağı (`kapak: {medyaId}`). Canlı
  /// `GET tesisler` listesi yalnız kapak döndürür; galeriye bakılsaydı Yapboz ve Nerede Bu? hiç fotoğraf bulamazdı.
  /// Kapak tam genişlikte gösterildiği için 1600 boy istenir (sunucu yalnız 800 ve 1600 kabul eder).
  static String? photoOf(Map<String, dynamic> j) {
    final gallery = [for (final g in (j['gorseller'] as List?) ?? const []) ?PlaceMappers.galleryImage(g)].firstOrNull?.url;
    if (gallery != null) return gallery;
    final kapak = j['kapak'];
    final medyaId = kapak is Map ? '${kapak['medyaId'] ?? ''}'.trim() : '';
    return medyaId.isEmpty ? null : '${LiveEndpoints.mediaUrl(medyaId)}?boy=1600';
  }

  /// Yapbozda en çok bu kadar aday fotoğraf (ilki yüklenemezse sıradaki denenir).
  static const puzzlePhotoCount = 5;

  /// Herkese aynı gün aynı fotoğraf: gün tohumlu karıştırma (Nerede Bu?'dan farklı tohum). Günün Nerede Bu? yerleri
  /// sona: yapboz bitince yerin adı görünür, aynı gün Nerede Bu?'nun cevabını vermesin.
  static List<PuzzlePhoto> pickPuzzlePhotos(List<Map<String, dynamic>> rows, {required DateTime day}) {
    final where = {for (final r in pickRounds(rows, day: day)) r.id};
    final photos = <PuzzlePhoto>[
      for (final j in rows)
        if (photoOf(j) case final url?)
          if ('${j['ad'] ?? ''}'.trim() case final title when title.isNotEmpty) PuzzlePhoto(id: PlaceMappers.id(j), title: title, imageUrl: url),
    ];
    final seed = day.year * 10000 + day.month * 100 + day.day;
    photos.shuffle(math.Random(seed * 31 + 7));
    // Sıralama yerine ayırma: karışık sıra iki grupta da korunur.
    return [...photos.where((p) => !where.contains(p.id)), ...photos.where((p) => where.contains(p.id))].take(puzzlePhotoCount).toList();
  }

  /// Gün tohumlu karıştırma; görselliler önce, en çok [whereRoundCount].
  static List<WhereRound> pickRounds(List<Map<String, dynamic>> rows, {required DateTime day}) {
    final rounds = <WhereRound>[
      for (final j in rows.where(PlaceMappers.hasCoordinates))
        WhereRound(
          id: PlaceMappers.id(j),
          title: '${j['ad'] ?? ''}'.trim(),
          imageUrl: photoOf(j),
          lat: (j['enlem'] as num).toDouble(),
          lng: (j['boylam'] as num).toDouble(),
          hint: '${j['adres'] ?? ''}'.trim().isEmpty ? null : '${j['adres']}'.trim(),
        ),
    ].where((r) => r.title.isNotEmpty).toList();
    final seed = day.year * 10000 + day.month * 100 + day.day;
    rounds
      ..shuffle(math.Random(seed))
      ..sort((a, b) => (a.imageUrl == null ? 1 : 0).compareTo(b.imageUrl == null ? 1 : 0));
    return rounds.take(whereRoundCount).toList();
  }
}
