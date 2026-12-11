import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/buan/buan_celebration.dart';
import '../../models/buan/buan_task.dart';
import '../../models/buan_tasks/daily_spin.dart';
import '../../models/buan_tasks/photo_report.dart';
import '../../models/buan_tasks/quiz.dart';
import '../../models/buan_tasks/referral.dart';
import '../../models/buan_tasks/steps.dart';
import '../../models/buan_tasks/watch_video.dart';
import '../buan_tasks_service.dart';
import 'mappers/buan_mappers.dart';

/// Canlı BU'AN görev akışları. Yalnız Günlük Şans var: `buan/gorevler`deki `SANS` türlü görev; çark sunucuda döner
/// (`buan/gorevler/{kod}/tamamla`), puan hemen Bursa Hesabı cüzdanına yazılır. İzle, adım, soru, davet ve Çek Kazan
/// uçları henüz yok → [UnavailableException] (rotaları canlıda kapalı).
class LiveBuanTasksService extends BuanTasksService {
  /// [deviceId]: kurulum kimliği (`cihazKimligi`); [platform]: `HEALTHKIT` (iOS) | `GOOGLE_FIT` (Health Connect).
  LiveBuanTasksService(super.live, {String Function()? deviceId, String Function()? stepSource})
    : _live = live,
      _deviceId = deviceId ?? (() => 'bilinmiyor'),
      _stepSource = stepSource ?? (() => 'CIHAZ');

  final String Function() _deviceId;
  final String Function() _stepSource;

  final DioClient _live;

  /// Son okunan şans görevinin kodu (çevirmede tekrar liste istenmesin).
  String? _spinCode;

  static Future<ApiResult<T>> _none<T>() async => Failure<T>(const UnavailableException());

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
    );
  }

  @override
  Future<ApiResult<WatchVideo>> currentVideo() => _none();

  @override
  Future<ApiResult<void>> videoHeartbeat(String id, {required int positionSec, required int watchedSec}) => _none();

  @override
  Future<ApiResult<VideoCompleteResult>> completeVideo(String id, {required int watchedSec}) => _none();

  /// Mobil BU'AN kapalıysa (`mobil-durumu` `etkin:false`) özellik yok. Hedef ve ödül `buan/gorevler`deki ADIM
  /// görevlerinden: tamamlanmamış en düşük eşik (hepsi bittiyse en yükseği). Günün toplamı cihazdan gelir.
  @override
  Future<ApiResult<StepsSummary>> steps() async {
    final status = await _live.get(LiveEndpoints.buanMobileStatus, parse: Json.map);
    if (status case Failure(:final error)) return Failure(error);
    if (status.dataOrNull?['etkin'] != true) return const Failure(UnavailableException());
    final r = await _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.rows);
    if (r case Failure(:final error)) return Failure(error);
    final tasks = [
      for (final j in r.dataOrNull!) BuanMappers.task(j),
    ].where((t) => t.type == BuanTaskType.steps && t.stepGoal != null).toList()..sort((a, b) => a.stepGoal!.compareTo(b.stepGoal!));
    if (tasks.isEmpty) return const Failure(NotFoundException());
    final open = tasks.where((t) => !t.isDone && !t.isLocked).toList();
    final next = open.isEmpty ? tasks.last : open.first;
    final now = DateTime.now();
    return Success(
      StepsSummary(date: DateTime(now.year, now.month, now.day), goal: next.stepGoal!, reward: next.points, claimed: open.isEmpty),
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
    final base = (await this.steps()).dataOrNull ?? StepsSummary(date: DateTime.tryParse(date) ?? DateTime.now(), goal: 0, reward: 0);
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


  @override
  Future<ApiResult<Quiz?>> activeQuiz() => _none();

  @override
  Future<ApiResult<QuizAnswerResult>> answer(String quizId, {required String questionId, String? optionId, required int elapsedMs}) =>
      _none();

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

  @override
  Future<ApiResult<List<PhotoReportType>>> reportTypes() => _none();

  @override
  Future<ApiResult<List<PhotoReport>>> myReports() => _none();

  @override
  Future<ApiResult<PhotoReport>> submitReport(PhotoReportDraft draft) => _none();
}
