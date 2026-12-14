import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/buan/buan_celebration.dart';
import '../../models/buan/buan_task.dart';
import '../../models/buan/buan_transaction.dart';
import '../../models/buan_tasks/daily_spin.dart';
import '../../models/buan_tasks/photo_report.dart';
import '../../models/buan_tasks/quiz.dart';
import '../../models/buan_tasks/referral.dart';
import '../../models/buan_tasks/steps.dart';
import '../../models/buan_tasks/watch_video.dart';
import '../buan_tasks_service.dart';
import 'live_document_uploader.dart';
import 'mappers/buan_mappers.dart';

/// Canlı BU'AN görev akışları: Günlük Şans (`SANS` görevi; çark sunucuda döner, `buan/gorevler/{kod}/tamamla`),
/// İzle Kazan (`VIDEO_IZLE`; `…/izleme` → `…/izleme/tamamla`), Cevapla Kazan (`BILGI_YARISMASI`; `…/yarisma` →
/// `…/yarisma/cevap` → `…/yarisma/tamamla`), Çek Kazan ve Fikrin ile Kazan (`FOTOGRAF` / `FIKIR`; fotoğraf
/// `BUAN_FOTOGRAF` belgesi olarak yüklenir → `…/tamamla {metin, konu, belgeId?, konum?}`, panel onayı), adım,
/// uygulama girişi, davet.
class LiveBuanTasksService extends BuanTasksService {
  /// [deviceId]: kurulum kimliği (`cihazKimligi`); [platform]: `HEALTHKIT` (iOS) | `GOOGLE_FIT` (Health Connect).
  /// [uploader]: Çek Kazan fotoğrafının üç adımlı belge yüklemesi (testte sahte depo). [session] oturum değişince
  /// bildirir, [userId] oturumdaki kullanıcıyı verir: kullanıcı değişince (çıkış, başka hesapla giriş) açık izleme ve
  /// yarışma oturumları bırakılır ([clearSessions]).
  LiveBuanTasksService(
    super.live, {
    String Function()? deviceId,
    String Function()? stepSource,
    DateTime Function()? now,
    LiveDocumentUploader? uploader,
    Listenable? session,
    String? Function()? userId,
  }) : _live = live,
       _deviceId = deviceId ?? (() => 'bilinmiyor'),
       _stepSource = stepSource ?? (() => 'CIHAZ'),
       _now = now ?? DateTime.now,
       _uploader = uploader ?? LiveDocumentUploader(live),
       _userId = userId {
    _owner = userId?.call();
    session?.addListener(_onSession);
  }

  final String Function() _deviceId;
  final String Function() _stepSource;
  final DateTime Function() _now;
  final LiveDocumentUploader _uploader;
  final String? Function()? _userId;

  /// Açık oturumların ait olduğu kullanıcı.
  String? _owner;

  /// [clearSessions]'ta artar: o sırada süren başlatma isteğinin token'ı saklanmaz.
  int _epoch = 0;

  void _onSession() {
    final id = _userId?.call();
    if (id == _owner) return;
    _owner = id;
    clearSessions();
  }

  /// Oturum kapandı ya da hesap değişti: izleme ve yarışma token'ları ile bağlanmamış son fotoğraf belgesi bırakılır;
  /// sonraki kişi öncekinin oturumunu kullanmaz (sunucu `izleme_gecersiz` / `yarisma_gecersiz` dönerdi).
  void clearSessions() {
    _epoch++;
    _watchSessions.clear();
    _watchStarting.clear();
    _quizTokens.clear();
    _uploadedPhoto = null;
    _uploadedDocument = null;
  }

  final DioClient _live;

  /// Son okunan şans görevinin kodu (çevirmede tekrar liste istenmesin).
  String? _spinCode;

  Future<ApiResult<Map<String, dynamic>>> _spinTask() async {
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data, :final fromCache) => switch (data.where(BuanMappers.isSpin).firstOrNull) {
        final j? => Success(j, fromCache: fromCache),
        null => const Failure(NotFoundException()),
      },
    };
  }

  @override
  Future<ApiResult<DailySpinStatus>> spinStatus() async {
    final r = await _spinTask();
    if (r case Success(:final data)) _spinCode = BuanMappers.task(data).id;
    return r.map(BuanMappers.spinStatus);
  }

  /// Sonuç (dilim sırası, tutar) sunucuda seçilir. Hak dolduysa 422 (`buan.donem_hakki_doldu`).
  @override
  Future<ApiResult<SpinResult>> spin(String idempotencyKey) async {
    var code = _spinCode;
    if (code == null) {
      final r = await _spinTask();
      if (r case Failure(:final error)) return Failure(error);
      code = _spinCode = BuanMappers.task(r.dataOrNull!).id;
    }
    return _live.post(
      LiveEndpoints.buanTaskComplete(code),
      body: const <String, dynamic>{},
      parse: (d) => BuanMappers.spinResult(Json.map(d)),
      // Zaman aşımından sonraki yeniden deneme aynı anahtarla gider: sunucu çevirmeyi ikinci kez yazmaz (oyunlardaki
      // `tamamla` çağrısı gibi).
      headers: {'Idempotency-Key': idempotencyKey},
    );
  }

  /// İzle Kazan: `buan/gorevler`deki oynatılabilir `VIDEO_IZLE` görevi ([taskId] verilmişse o; yoksa ilk yapılabilir,
  /// hiçbiri yapılabilir değilse ilki: ekran kilit nedenini gösterir). Hiç izleme görevi yoksa
  /// [UnavailableException]: sayfa açık durmaz. Sıradaki videolar öteki yapılabilir video görevleridir. Süre sunucuda
  /// ölçülür; istemcinin izlenen saniyesi yalnız ekrandaki ilerleme içindir.
  @override
  Future<ApiResult<WatchVideo>> currentVideo({String? taskId}) async {
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data, :final fromCache) => () {
        final tasks = [
          for (final j in data)
            if (_isWatch(j)) (row: j, task: BuanMappers.task(j)),
        ];
        if (tasks.isEmpty) return const Failure<WatchVideo>(UnavailableException());
        // Bilinmeyen ya da eskimiş kod (görev pasif, yayın bitti, Keşfet önbelleği, bildirim): kodsuz seçime düşülür.
        final pick =
            (taskId == null ? null : tasks.where((e) => e.task.id == taskId).firstOrNull) ??
            tasks.where((e) => e.task.status == BuanTaskStatus.available).firstOrNull ??
            tasks.first;
        final upNext = [
          for (final e in tasks)
            if (e.task.id != pick.task.id && e.task.status == BuanTaskStatus.available)
              UpcomingVideo(id: e.task.id, title: e.task.title, reward: e.task.points),
        ];
        return Success(watchVideo(pick.row, pick.task).copyWith(upNext: upNext), fromCache: fromCache);
      }(),
    };
  }

  /// Oynatma başlayınca (ilk heartbeat) izleme oturumu açılır: `POST buan/gorevler/{kod}/izleme`. Sonraki heartbeat'ler
  /// açık oturumu sürdürür; yeni oturum öncekini geçersiz kıldığından her seferinde başlatılmaz, yalnız ömrü dolunca
  /// yenisi açılır. Başarıda oturumun eşiği döner (`gerekenSaniye`; en erken an ve ömür yanıtın alındığı andan sayılır,
  /// cihaz saati yanlış olsa da tutar).
  @override
  Future<ApiResult<WatchSession?>> videoHeartbeat(String id, {required int positionSec, required int watchedSec}) async =>
      (await _watchSession(id)).map<WatchSession?>((s) => WatchSession(requiredSec: s.requiredSec, earliestCompleteAt: s.earliestAt));

  /// `POST …/izleme/tamamla {izlemeToken}`. Aynı token tekrar gönderilirse aynı sonuç döner (ağ kesintisinde ve
  /// `izleme_erken`'de oturum korunur; bekleme ve tek yeniden deneme ekranda, kalan süre gösterilerek).
  /// `izleme_suresi_doldu` / `izleme_gecersiz`: oturum bırakılır, sonraki heartbeat yenisini açar (ekran bunu kendisi
  /// yapar ve tamamlamayı yeni oturumun en erken anına kurar).
  @override
  Future<ApiResult<VideoCompleteResult>> completeVideo(String id, {required int watchedSec}) async {
    final r = await _completeWatch(id);
    switch (r) {
      case Success():
        _watchSessions.remove(id);
      case Failure(error: ValidationException(code: 'buan.izleme_suresi_doldu' || 'buan.izleme_gecersiz')):
        _watchSessions.remove(id);
      case Failure():
    }
    return r;
  }

  Future<ApiResult<VideoCompleteResult>> _completeWatch(String id) async {
    final s = await _watchSession(id);
    if (s case Failure(:final error)) return Failure(error);
    return _live.post(
      LiveEndpoints.buanWatchComplete(id),
      body: {'izlemeToken': s.dataOrNull!.token},
      parse: (d) => watchResult(Json.map(d)),
    );
  }

  /// Açık izleme oturumu (görev kodu → token). Sunucu kişi başına tek aktif oturum tutar (yeni oturum öncekini geçersiz
  /// kılar): yalnız son başlatılan saklanır, başka videoya dönülünce yenisi açılır. Oturum, sunucu reddedene
  /// (`izleme_suresi_doldu` / `izleme_gecersiz`), tamamlanana ya da sunucudaki ömrü dolana dek kullanılır. Ömür yanıtın
  /// alındığı yerel andan sayılır ([_WatchSession.validUntil]); cihaz saati ileride ya da geride olsa da kaymaz. Aynı
  /// anda iki başlatma isteği gitmesin diye süren istek paylaşılır.
  final Map<String, _WatchSession> _watchSessions = {};
  final Map<String, Future<ApiResult<_WatchSession>>> _watchStarting = {};

  Future<ApiResult<_WatchSession>> _watchSession(String code) {
    if (_watchSessions[code] case final s?) {
      if (s.validAt(_now())) return Future.value(Success(s));
      // Ömrü doldu (ör. oynatıp çıkıldı, çok sonra dönüldü): sunucu `izleme_suresi_doldu` dönerdi; yenisi açılır.
      _watchSessions.remove(code);
    }
    return _watchStarting[code] ??= () async {
      final epoch = _epoch;
      try {
        final r = await _live.post(
          LiveEndpoints.buanWatchStart(code),
          body: const <String, dynamic>{},
          parse: (d) => _WatchSession.fromJson(Json.map(d), receivedAt: _now()),
        );
        if (r case Success(:final data) when epoch == _epoch) {
          _watchSessions
            ..clear()
            ..[code] = data;
        }
        return r;
      } finally {
        if (epoch == _epoch) unawaited(_watchStarting.remove(code));
      }
    }();
  }

  static const watchType = BuanMappers.watchType;

  /// Oynatılabilir izleme görevi: türü `VIDEO_IZLE`, YouTube kimliği ve süresi var (sözleşme: kimliği ya da süresi
  /// olmayan görev listelenmez).
  static bool _isWatch(Map<String, dynamic> j) {
    if ('${j['tur']}'.toUpperCase() != watchType || videoIdOf(j) == null) return false;
    final data = j['turVerisi'];
    return data is Map && ((data['sureSaniye'] as num?) ?? 0) > 0;
  }

  /// `turVerisi.videoKimligi`; panel tam bağlantı girdiyse (`youtube.com/watch?v=…`, `youtu.be/…`) kimlik ayıklanır.
  static String? videoIdOf(Map<String, dynamic> j) {
    final data = j['turVerisi'];
    final raw = data is Map ? '${data['videoKimligi'] ?? ''}'.trim() : '';
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.host.contains('youtu')) {
      final id = uri.queryParameters['v'] ?? (uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '');
      return id.isEmpty ? null : id;
    }
    return raw;
  }

  /// `VIDEO_IZLE` görevi → [WatchVideo]. Bu dönem tamamlanmış ya da onayda olan video [WatchVideo.completed]; onayda
  /// olan [WatchVideo.pendingApproval]; yaş kilidi [WatchVideo.lock]. Kaynak etiketi görevin `altBaslik`'ı. Sıradaki
  /// videoları [currentVideo] doldurur.
  static WatchVideo watchVideo(Map<String, dynamic> j, BuanTask t) {
    final data = j['turVerisi'] is Map ? (j['turVerisi'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final percent = (data['izlemeYuzdesi'] as num?)?.toDouble();
    return WatchVideo(
      id: t.id,
      youtubeId: videoIdOf(j)!,
      title: t.title,
      source: t.subtitle,
      durationSec: (data['sureSaniye'] as num?)?.toInt() ?? 0,
      reward: t.points,
      completed: t.status == BuanTaskStatus.done || t.status == BuanTaskStatus.pending || t.lock == BuanTaskLock.limit,
      completeRatio: percent != null && percent > 0 && percent <= 100 ? percent / 100 : 0.9,
      nextAvailableAt: t.availableAt,
      pendingApproval: t.status == BuanTaskStatus.pending,
      lock: t.lock,
      minAge: t.minAge,
      maxAge: t.maxAge,
    );
  }

  /// `GorevTamamlamaSonucu` → [VideoCompleteResult]; onaya düşen puan henüz kazanılmış sayılmaz (0, [pending]).
  static VideoCompleteResult watchResult(Map<String, dynamic> j) {
    final r = BuanMappers.completeResult(j);
    final earned = r.status == BuanTaskStatus.done;
    return VideoCompleteResult(
      awarded: earned ? r.awarded ?? 0 : 0,
      pending: !earned,
      nextAvailableAt: DateTime.tryParse('${j['sonrakiZaman'] ?? ''}'),
    );
  }

  /// Mobil BU'AN kapalıysa (`mobil-durumu` `etkin:false`) özellik yok. Hedef ve ödül `buan/gorevler`deki ADIM
  /// görevlerinden: yapılabilir en düşük eşik (hepsi bittiyse en yükseği). Günün toplamı cihazdan gelir.
  @override
  Future<ApiResult<StepsSummary>> steps() => _steps();

  /// Yalnız yapılabilir eşik açıktır: onay bekleyen (`ONAY_BEKLIYOR`) ya da bugün işlenmiş eşiği yeniden bildirmek bir
  /// şey kazandırmaz (`ZATEN_ISLENDI`). [processed]: bugünün bildiriminde sunucunun işlediği eşik görevleri; çok haklı
  /// görev ("haftada 3") gün içinde tamamlansa da listede yapılabilir kalır. [pendingNow]: bu bildirimle onaya düşen
  /// puan var.
  Future<ApiResult<StepsSummary>> _steps({Set<String> processed = const {}, bool pendingNow = false}) async {
    final status = await _live.get(LiveEndpoints.buanMobileStatus, parse: Json.map);
    if (status case Failure(:final error)) return Failure(error);
    if (status.dataOrNull?['etkin'] != true) return const Failure(UnavailableException());
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    if (r case Failure(:final error)) return Failure(error);
    final tasks = [
      for (final j in r.dataOrNull!) BuanMappers.task(j),
    ].where((t) => t.type == BuanTaskType.steps && t.stepGoal != null).toList()..sort((a, b) => a.stepGoal!.compareTo(b.stepGoal!));
    if (tasks.isEmpty) return const Failure(NotFoundException());
    final open = tasks.where((t) => t.status == BuanTaskStatus.available && !processed.contains(t.id)).toList();
    final next = open.isEmpty ? tasks.last : open.first;
    final now = _now();
    return Success(
      StepsSummary(
        date: DateTime(now.year, now.month, now.day),
        goal: next.stepGoal!,
        reward: next.points,
        claimed: open.isEmpty,
        pendingApproval: open.isEmpty && (pendingNow || tasks.any((t) => t.status == BuanTaskStatus.pending)),
      ),
    );
  }

  /// `POST buan/adim {tarih, adimSayisi, cihazKimligi, kaynak}`: günün toplamı (artış değil); eşiği geçen ADIM görevi
  /// sunucuda bir kez tamamlanır (`kazanilanPuan`). 403 `buan.mobil_kanal_gerekli`: oturum mobil girişten değil.
  @override
  Future<ApiResult<StepsSummary>> reportSteps({required String date, required int steps}) async {
    final r = await _live.post(
      LiveEndpoints.buanSteps,
      body: {'tarih': date, 'adimSayisi': steps, 'cihazKimligi': _deviceId(), 'kaynak': _stepSource()},
      parse: Json.map,
    );
    if (r case Failure(:final error)) return Failure(error);
    final j = r.dataOrNull!;
    // Yanıtın `gorevler`i eşiği geçilen ADIM görevlerinin bu bildirimdeki sonucu (yazılacak, onay bekliyor, zaten
    // işlendi, hakkı dolu): hiçbiri bugün yeniden alınamaz. Dünün bildirimi bugünün eşiklerini etkilemez.
    final now = _now();
    final day = DateTime.tryParse(date);
    final today = day != null && day.year == now.year && day.month == now.month && day.day == now.day;
    final processed = <String>{
      if (today)
        for (final g in j['gorevler'] is List ? j['gorevler'] as List : const <Object?>[])
          if (g is Map && g['gorevKodu'] is String) g['gorevKodu'] as String,
    };
    final pendingNow = today && ((j['onayBekleyenPuan'] as num?) ?? 0) > 0;
    // Bildirim işlendi; ardından özet okunamazsa hedef 0 = "özet bilinmiyor" (ekran eski hedef ve ödülü korur).
    final base =
        (await _steps(processed: processed, pendingNow: pendingNow)).dataOrNull ??
        StepsSummary(date: day ?? now, goal: 0, reward: 0);
    return Success(base.copyWith(steps: (j['adimSayisi'] as num?)?.toInt() ?? steps, awarded: (j['kazanilanPuan'] as num?)?.toInt() ?? 0));
  }

  /// `GET buan/kutlamalar` → görüldü damgasından sonraki kazanımlar (web ile ortak damga).
  Future<ApiResult<BuanCelebration>> celebrations() =>
      _live.get(LiveEndpoints.buanCelebrations, parse: (d) => BuanMappers.celebration(Json.map(d)));

  /// `POST buan/kutlamalar/goruldu {an}` → 204; damga geri gitmez.
  Future<ApiResult<void>> markCelebrationsSeen(String at) =>
      _live.post(LiveEndpoints.buanCelebrationsSeen, body: {'an': at}, parse: Json.ignore);

  /// `POST buan/uygulama-girisi {cihazKimligi}` → kazanılan puan (günde bir; aynı gün ikinci çağrı 0).
  Future<ApiResult<int>> appLogin() => _live.post(
    LiveEndpoints.buanAppLogin,
    body: {'cihazKimligi': _deviceId()},
    parse: (d) => (Json.map(d)['kazanilanPuan'] as num?)?.toInt() ?? 0,
  );


  /// Cevapla Kazan: `buan/gorevler`deki `BILGI_YARISMASI` görevi ([taskId] verilmişse o, yoksa ilk yapılabilir; hiçbiri
  /// yapılabilir değilse ilki) için `POST buan/gorevler/{kod}/yarisma` oturumu açılır. Hiç bilgi yarışması görevi yoksa
  /// (tür kapalı ya da görev yok) [UnavailableException]: ekran açık durmaz. Görev kilitliyse (hak doldu, yaş, bitti)
  /// oturum açılmaz, sorusuz yarışma döner. Başlatmadaki `donem_hakki_doldu` / `yas_uygun_degil` de öyle. Yeni oturum
  /// öncekini sunucuda geçersiz kılar (kişi başına tek aktif yarışma).
  @override
  Future<ApiResult<Quiz?>> activeQuiz({String? taskId}) async {
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    if (r case Failure(:final error)) return Failure(error);
    final quizzes = [
      for (final j in r.dataOrNull!)
        if (BuanMappers.isQuiz(j)) BuanMappers.task(j),
    ];
    if (quizzes.isEmpty) return const Failure(UnavailableException());
    // Bilinmeyen ya da eskimiş kod (görev pasif, yayın bitti, Keşfet önbelleği, bildirim): kodsuz seçime düşülür.
    final t =
        (taskId == null ? null : quizzes.where((t) => t.id == taskId).firstOrNull) ??
        quizzes.where((t) => t.status == BuanTaskStatus.available).firstOrNull ??
        quizzes.first;
    _quizTokens.remove(t.id);
    if (t.status != BuanTaskStatus.available) return Success(BuanMappers.quizClosed(t));
    final epoch = _epoch;
    final s = await _live.post(LiveEndpoints.buanQuizStart(t.id), body: const <String, dynamic>{}, parse: Json.map);
    switch (s) {
      case Success(:final data):
        final token = '${data['yarismaToken'] ?? ''}'.trim();
        if (token.isEmpty) return const Failure(ParseException('yarismaToken yok'));
        // Yanıt gelene kadar oturum kapandıysa (çıkış, hesap değişimi) token saklanmaz.
        if (epoch == _epoch) _quizTokens[t.id] = token;
        return Success(BuanMappers.quiz(t, data));
      case Failure(error: ValidationException(code: QuizCodes.periodFull, :final extras)):
        return Success(
          BuanMappers.quizClosed(t, lock: BuanTaskLock.limit, availableAt: DateTime.tryParse('${extras['sonrakiZaman'] ?? ''}')),
        );
      case Failure(error: ValidationException(code: QuizCodes.ageMismatch)):
        return Success(BuanMappers.quizClosed(t, lock: BuanTaskLock.age));
      case Failure(:final error):
        return Failure(error);
    }
  }

  /// `POST …/yarisma/cevap {yarismaToken, soruId, secenek, sureMs}`. [optionId] oturumdaki şık sırasıdır; null = süre
  /// doldu (yanlış sayılır, doğru şık yine döner). Aynı soru aynı şıkla yeniden gönderilirse aynı sonuç döner (ağ
  /// kesintisinde güvenle yeniden dene). Oturum geçersiz ya da süresi dolduysa token bırakılır: yarışma yeniden başlar.
  @override
  Future<ApiResult<QuizAnswerResult>> answer(String quizId, {required String questionId, String? optionId, required int elapsedMs}) async {
    final token = _quizTokens[quizId];
    if (token == null) return const Failure(ValidationException(code: QuizCodes.invalid));
    final r = await _live.post(
      LiveEndpoints.buanQuizAnswer(quizId),
      body: {
        'yarismaToken': token,
        'soruId': questionId,
        'secenek': optionId == null ? null : int.tryParse(optionId),
        'sureMs': elapsedMs.clamp(0, maxAnswerMs),
      },
      parse: (d) => BuanMappers.quizAnswer(Json.map(d)),
    );
    if (r case Failure(error: ValidationException(code: QuizCodes.invalid || QuizCodes.expired))) _quizTokens.remove(quizId);
    return r;
  }

  /// `POST …/yarisma/tamamla {yarismaToken}`: puan sunucunun saydığı doğrulardan, eşik geçildiyse yazılır. Aynı token
  /// yeniden gönderilirse aynı sonuç döner; bu yüzden ağ hatasında token korunur.
  @override
  Future<ApiResult<QuizResult>> completeQuiz(String quizId) async {
    final token = _quizTokens[quizId];
    if (token == null) return const Failure(ValidationException(code: QuizCodes.invalid));
    final r = await _live.post(
      LiveEndpoints.buanQuizComplete(quizId),
      body: {'yarismaToken': token},
      parse: (d) => BuanMappers.quizResult(Json.map(d)),
    );
    switch (r) {
      case Success():
      case Failure(error: ValidationException(code: QuizCodes.invalid || QuizCodes.expired)):
        _quizTokens.remove(quizId);
      case Failure():
    }
    return r;
  }

  /// Açık yarışma oturumları: görev kodu → `yarismaToken` (izleme oturumları gibi serviste; ekran token görmez).
  final Map<String, String> _quizTokens = {};

  /// `sureMs` üst sınırı (sözleşme: 0–600000).
  static const maxAnswerMs = 600000;

  /// `buan/davet-baglantim` + DAVET görevlerinin en yüksek tutarı (davet edene ödül). Haftalık sınır ve kişi listesi
  /// bu API'de yok; sayılar (eşleşen, tamamlanan, kazanılan) gelir.
  @override
  Future<ApiResult<Referral>> referral() async {
    final r = await _live.get(LiveEndpoints.buanInviteLink, parse: Json.map);
    if (r case Failure(:final error)) return Failure(error);
    final j = r.dataOrNull!;
    final tasks = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    var reward = 0;
    for (final t in tasks.dataOrNull ?? const <Map<String, dynamic>>[]) {
      final v = t['tutar'];
      if ('${t['tur']}'.toUpperCase() == 'DAVET' && v is num && v > reward) reward = v.toInt();
    }
    int n(Object? v) => v is num ? v.toInt() : 0;
    return Success(
      Referral(
        code: '${j['kod'] ?? ''}',
        inviterReward: reward,
        inviteeReward: 0,
        link: j['baglanti'] as String?,
        matched: n(j['eslesen']),
        completed: n(j['tamamlanan']),
        earned: n(j['kazanilanPuan']),
      ),
    );
  }

  /// Çek Kazan / Fikrin ile Kazan sekmeleri: `buan/gorevler`deki `FOTOGRAF` ve `FIKIR` görevleri (her biri bir sekme;
  /// tema → görev). Sıra: Güzellik, Sorun, öteki fotoğraf görevleri, fikir. Hiçbiri yoksa (tür kapalı)
  /// [UnavailableException]: sayfa açık durmaz.
  @override
  Future<ApiResult<List<PhotoReportType>>> reportTypes() async {
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    if (r case Failure(:final error)) return Failure(error);
    final fromCache = r is Success<List<Map<String, dynamic>>> && r.fromCache;
    final tasks = [
      for (final j in r.dataOrNull!)
        if (BuanMappers.task(j) case final t when t.type == BuanTaskType.photo || t.type == BuanTaskType.idea) t,
    ];
    if (tasks.isEmpty) return const Failure(UnavailableException());
    int rank(BuanTask t) => switch ((t.type, t.photoTheme)) {
      (BuanTaskType.photo, 'GUZELLIK') => 0,
      (BuanTaskType.photo, 'SORUN') => 1,
      (BuanTaskType.photo, _) => 2,
      _ => 3,
    };
    final sorted = [
      for (final (i, t) in tasks.indexed) (i, t),
    ]..sort((a, b) => rank(a.$2) != rank(b.$2) ? rank(a.$2).compareTo(rank(b.$2)) : a.$1.compareTo(b.$1));
    final types = [for (final (_, t) in sorted) BuanMappers.reportType(t)];
    _reportTitles
      ..clear()
      ..addEntries(types.map((t) => MapEntry(t.id, t.label)));
    return Success(types, fromCache: fromCache);
  }

  /// Son okunan sekmelerin adları (görev kodu → ad): yeni gönderinin satır başlığı.
  final Map<String, String> _reportTitles = {};

  /// Gönderilerim: `GET buan/gorevlerim?tur=FIKIR&tur=FOTOGRAF` (süzgeç sunucuda; sayfalı sonuçta istemci süzgeci boş
  /// sayfa üretebilir). İlk sayfa, en yeni önce.
  @override
  Future<ApiResult<List<PhotoReport>>> myReports() => _live.get(
    LiveEndpoints.buanMyTasks,
    query: {
      'sayfa': 1,
      'boyut': reportsPageSize,
      LiveEndpoints.buanMyTasksType: const ['FIKIR', 'FOTOGRAF'],
    },
    parse: (d) => Json.list(d, BuanMappers.photoReport),
  );

  static const reportsPageSize = 20;

  /// `GET dosya/{belgeId}?goruntule=true` → `{url}` (imzalı, 15 dk; yalnız sahibi). Belge `AKTIF`/`TEMIZ` değilse
  /// 404 `dosya.erisilemez` → ekran yer tutucu çizer. Adres saklanmaz.
  @override
  Future<ApiResult<String>> photoUrl(String documentId) async {
    final r = await _live.get(LiveEndpoints.file(documentId), query: LiveEndpoints.fileViewQuery, parse: Json.map);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => switch ('${data['url'] ?? ''}'.trim()) {
        final url when url.startsWith('https://') => Success(url),
        _ => const Failure(NotFoundException(code: 'dosya.erisilemez')),
      },
    };
  }

  /// Fikir: `tamamla {metin, konu?}`. Fotoğraf: önce `BUAN_FOTOGRAF` belgesi (yükle → PUT → tamamla), sonra
  /// `tamamla {metin, konu?, belgeId, konum?}`; taramayı beklemez. Konum yalnız taslakta varsa (kullanıcı açıkça
  /// ekledi). Aynı fotoğraf yeniden denenirse (gönderim reddi, ağ hatası) yeniden yüklenmez; belge geçersiz ya da
  /// kullanılmışsa bırakılır. Sonuç her zaman panel onayı bekler (`ONAY_BEKLIYOR`).
  @override
  Future<ApiResult<PhotoReport>> submitReport(PhotoReportDraft draft) async {
    final photo = draft.photo;
    String? documentId;
    if (photo != null) {
      documentId = identical(photo, _uploadedPhoto) ? _uploadedDocument : null;
      if (documentId == null) {
        final name = draft.photoName ?? 'cek.jpg';
        final mime = draft.photoMime ?? LiveDocumentUploader.sniffImageMime(photo) ?? LiveDocumentUploader.mimeOf(name);
        final up = await _uploader.uploadBytes(bytes: photo, fileName: name, mime: mime, entityType: LiveDocumentUploader.buanPhoto);
        if (up case Failure(:final error)) return Failure(error);
        documentId = up.dataOrNull;
        _uploadedPhoto = photo;
        _uploadedDocument = documentId;
      }
    }
    final lat = draft.latitude, lng = draft.longitude;
    final r = await _live.post(
      LiveEndpoints.buanTaskComplete(draft.typeId),
      body: {
        'metin': draft.note,
        'konu': ?draft.categoryId,
        'belgeId': ?documentId,
        if (photo != null && lat != null && lng != null) 'konum': {'enlem': lat, 'boylam': lng},
      },
      parse: Json.map,
    );
    switch (r) {
      case Success(:final data):
        _uploadedPhoto = null;
        _uploadedDocument = null;
        final s = BuanMappers.txStatus(data['durum']);
        return Success(
          PhotoReport(
            id: '${data['tamamlamaId'] ?? ''}',
            title: _reportTitles[draft.typeId] ?? '',
            createdAt: _now(),
            status: switch (s) {
              BuanTxStatus.pending => ReportStatus.pending,
              BuanTxStatus.rejected => ReportStatus.rejected,
              _ => ReportStatus.approved,
            },
            reward: (data['tutar'] as num?)?.toInt() ?? 0,
            documentId: documentId,
            topic: draft.categoryId,
            photo: photo != null,
          ),
        );
      case Failure(error: AppException(code: 'buan.belge_gecersiz' || 'buan.belge_kullanilmis')):
        _uploadedPhoto = null;
        _uploadedDocument = null;
        return Failure(r.errorOrNull!);
      case Failure(:final error):
        return Failure(error);
    }
  }

  /// Yüklenmiş ama henüz bir gönderiye bağlanmamış son fotoğraf (aynı bayt nesnesi) ve belgesi.
  Uint8List? _uploadedPhoto;
  String? _uploadedDocument;
}

/// `POST buan/gorevler/{kod}/izleme` yanıtı: oturum token'ı, gereken süre, en erken tamamlama anı ve yerel son
/// geçerlilik.
class _WatchSession {
  const _WatchSession({required this.token, required this.validUntil, this.requiredSec, this.earliestAt});

  /// Sunucunun duraklatma/ağ payı (`EkSureSaniye`): ömür alanları gelmezse ömür gereken + video süresi + bu pay.
  static const _extra = Duration(minutes: 30);

  /// Sunucunun mutlak anları (`enErkenTamamlamaAni`, `sonGecerlilikAni`) cihaz saatiyle karşılaştırılmaz: saat ileri ya
  /// da geri alınmışsa bekleme uzar ya da oturum her heartbeat'te yenilenirdi. İkisi de yanıtın alındığı yerel andan
  /// ([receivedAt]) sayılan sürelere çevrilir:
  /// - en erken an: [receivedAt] + `gerekenSaniye` (sunucunun anından hiç önce değil); `gerekenSaniye` yoksa sunucunun
  ///   anı kullanılır.
  /// - son geçerlilik: [receivedAt] + (`sonGecerlilikAni` − `enErkenTamamlamaAni`) + `gerekenSaniye`, yani sunucudaki
  ///   ömür (gereken + video süresi + 30 dk). İki an aynı sunucu saatinden geldiği için fark cihaz saatinden
  ///   etkilenmez. Alanlardan biri yoksa [receivedAt] + gereken + `sureSaniye` + 30 dk.
  factory _WatchSession.fromJson(Map<String, dynamic> j, {required DateTime receivedAt}) {
    final token = '${j['izlemeToken'] ?? ''}'.trim();
    if (token.isEmpty) throw const FormatException('izlemeToken yok');
    num? seconds(Object? v) => switch (v) {
      final num n when n >= 0 => n,
      _ => null,
    };
    final required = seconds(j['gerekenSaniye']);
    final requiredFor = Duration(milliseconds: ((required ?? 0) * 1000).ceil());
    final earliest = DateTime.tryParse('${j['enErkenTamamlamaAni'] ?? ''}');
    final last = DateTime.tryParse('${j['sonGecerlilikAni'] ?? ''}');
    final afterEarliest = earliest != null && last != null && !last.isBefore(earliest)
        ? last.difference(earliest)
        : Duration(milliseconds: ((seconds(j['sureSaniye']) ?? 0) * 1000).ceil()) + _extra;
    return _WatchSession(
      token: token,
      requiredSec: required?.ceil(),
      earliestAt: required != null ? receivedAt.add(requiredFor) : earliest,
      validUntil: receivedAt.add(requiredFor + afterEarliest),
    );
  }

  final String token;
  final int? requiredSec;
  final DateTime? earliestAt;

  /// Yerel saatle son geçerlilik (bkz. [_WatchSession.fromJson]): bu andan sonra saklı token kullanılmaz, yeni oturum
  /// açılır (sunucu `izleme_suresi_doldu` dönerdi).
  final DateTime validUntil;

  bool validAt(DateTime now) => now.isBefore(validUntil);
}
