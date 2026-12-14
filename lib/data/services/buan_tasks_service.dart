import 'package:dio/dio.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/buan_tasks/daily_spin.dart';
import '../models/buan_tasks/photo_report.dart';
import '../models/buan_tasks/quiz.dart';
import '../models/buan_tasks/referral.dart';
import '../models/buan_tasks/steps.dart';
import '../models/buan_tasks/watch_video.dart';

/// BUAN görevleri (E7–E12) uç noktaları. Puanlama tamamen sunucudadır;
/// istemci yalnız ilerleme bildirir ve sunucunun sonucunu gösterir.
class BuanTasksService {
  BuanTasksService(this._client);

  final DioClient _client;

  // E7 · Günlük Şans
  Future<ApiResult<DailySpinStatus>> spinStatus() => _client.get(ApiEndpoints.dailySpin, parse: (d) => DailySpinStatus.fromJson(Json.map(d)));

  Future<ApiResult<SpinResult>> spin(String idempotencyKey) =>
      _client.post(ApiEndpoints.dailySpin, parse: (d) => SpinResult.fromJson(Json.map(d)), headers: {'Idempotency-Key': idempotencyKey});

  // E8 · İzle Kazan. [taskId]: canlıda hangi izleme görevi (mock tek video döner, yok sayar).
  Future<ApiResult<WatchVideo>> currentVideo({String? taskId}) =>
      _client.get(ApiEndpoints.watchVideo, parse: (d) => WatchVideo.fromJson(Json.map(d)), cacheKey: 'buan.video');

  /// İzleme ilerlemesi. Canlıda ilk çağrı izleme oturumunu açar ve oturumun eşiğini ([WatchSession]) döner; mock'ta
  /// oturum yok (null).
  Future<ApiResult<WatchSession?>> videoHeartbeat(String id, {required int positionSec, required int watchedSec}) =>
      _client.post(ApiEndpoints.videoProgress(id), parse: (_) => null, body: {'positionSec': positionSec, 'watchedSec': watchedSec});

  Future<ApiResult<VideoCompleteResult>> completeVideo(String id, {required int watchedSec}) => _client.post(
    ApiEndpoints.videoComplete(id),
    parse: (d) => VideoCompleteResult.fromJson(Json.map(d)),
    body: {'watchedSec': watchedSec},
    // Video + gün: yeniden denemede aynı anahtar, ertesi gün (yeni dönem) yeni anahtar.
    headers: {'Idempotency-Key': 'video-$id-${DateTime.now().toIso8601String().substring(0, 10)}'},
  );

  // E9 · Bir Adım At
  Future<ApiResult<StepsSummary>> steps() =>
      _client.get(ApiEndpoints.steps, parse: (d) => StepsSummary.fromJson(Json.map(d)), cacheKey: 'buan.steps');

  Future<ApiResult<StepsSummary>> reportSteps({required String date, required int steps}) =>
      _client.post(ApiEndpoints.steps, parse: (d) => StepsSummary.fromJson(Json.map(d)), body: {'date': date, 'steps': steps});

  // E10 · Cevapla Kazan. Akış: [activeQuiz] (yarışmayı başlatır) → soru başına [answer] → [completeQuiz] (puan burada,
  // sunucunun saydığı doğrulardan). [taskId]: canlıda hangi bilgi yarışması görevi (mock tek yarışma döner, yok sayar).
  Future<ApiResult<Quiz?>> activeQuiz({String? taskId}) =>
      _client.get(ApiEndpoints.quizActive, parse: (d) => d == null ? null : Quiz.fromJson(Json.map(d)));

  Future<ApiResult<QuizAnswerResult>> answer(String quizId, {required String questionId, String? optionId, required int elapsedMs}) => _client.post(
    ApiEndpoints.quizAnswer(quizId),
    parse: (d) => QuizAnswerResult.fromJson(Json.map(d)),
    body: {'questionId': questionId, 'optionId': optionId, 'elapsedMs': elapsedMs},
  );

  Future<ApiResult<QuizResult>> completeQuiz(String quizId) =>
      _client.post(ApiEndpoints.quizComplete(quizId), parse: (d) => QuizResult.fromJson(Json.map(d)), body: const <String, dynamic>{});

  // E11 · Davet Et
  Future<ApiResult<Referral>> referral() =>
      _client.get(ApiEndpoints.referral, parse: (d) => Referral.fromJson(Json.map(d)), cacheKey: 'buan.referral');

  // E12 · Çek Kazan / Fikrin ile Kazan
  Future<ApiResult<List<PhotoReportType>>> reportTypes() =>
      _client.get(ApiEndpoints.photoReportTypes, parse: (d) => Json.list(d, PhotoReportType.fromJson), cacheKey: 'photoReport.types');

  Future<ApiResult<List<PhotoReport>>> myReports() => _client.get(ApiEndpoints.myPhotoReports, parse: (d) => Json.list(d, PhotoReport.fromJson));

  /// Gönderilerim satırındaki fotoğrafın önizleme adresi (yalnız sahibine, kısa ömürlü). Mock'ta satır kendi
  /// [PhotoReport.thumbnailUrl]'ünü taşır; belge yok.
  Future<ApiResult<String>> photoUrl(String documentId) async => const Failure(NotFoundException());

  // TODO(varsayım): "Fikir" sekmesi de /photo-reports'a type=idea (fotoğrafsız) gider; ApiEndpoints.ideas başka akışa ait sayıldı.
  Future<ApiResult<PhotoReport>> submitReport(PhotoReportDraft draft) {
    final form = FormData.fromMap({
      'type': draft.typeId,
      'category': ?draft.categoryId,
      'note': draft.note,
      if (draft.latitude != null) 'lat': draft.latitude,
      if (draft.longitude != null) 'lng': draft.longitude,
      if (draft.photo != null) 'photo': MultipartFile.fromBytes(draft.photo!, filename: draft.photoName ?? 'photo.jpg'),
    });
    return _client.upload(ApiEndpoints.photoReports, parse: (d) => PhotoReport.fromJson(Json.map(d)), form: form);
  }
}
