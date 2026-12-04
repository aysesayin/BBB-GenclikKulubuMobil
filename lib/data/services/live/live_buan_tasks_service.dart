import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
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
  LiveBuanTasksService(super.live) : _live = live;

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

  @override
  Future<ApiResult<StepsSummary>> steps() => _none();

  @override
  Future<ApiResult<StepsSummary>> reportSteps({required String date, required int steps}) => _none();

  @override
  Future<ApiResult<Quiz?>> activeQuiz() => _none();

  @override
  Future<ApiResult<QuizAnswerResult>> answer(String quizId, {required String questionId, String? optionId, required int elapsedMs}) =>
      _none();

  @override
  Future<ApiResult<Referral>> referral() => _none();

  @override
  Future<ApiResult<List<PhotoReportType>>> reportTypes() => _none();

  @override
  Future<ApiResult<List<PhotoReport>>> myReports() => _none();

  @override
  Future<ApiResult<PhotoReport>> submitReport(PhotoReportDraft draft) => _none();
}
