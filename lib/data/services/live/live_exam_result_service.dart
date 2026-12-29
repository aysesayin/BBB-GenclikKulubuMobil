import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/exam_result.dart';

/// Sınav sonuçlarım (yalnız canlı; web `hesabim/sinav-sonuclari`). Yanıtlar kişiye özeldir (`no-store`): çevrimdışı
/// önbelleğe yazılmaz. Görülemeyen ya da yayından kalkan sonuç 404 `sonuc.satir_bulunamadi`.
class LiveExamResultService {
  const LiveExamResultService(this._live);

  final DioClient _live;

  /// En yeni yayın önce.
  Future<ApiResult<List<ExamResult>>> results() => _live.get(LiveEndpoints.examResults, parse: (d) => Json.list(d, ExamResult.fromJson));

  Future<ApiResult<ExamResultDetail>> detail(String id) =>
      _live.get(LiveEndpoints.examResult(id), parse: (d) => ExamResultDetail.fromJson(Json.map(d)));

  /// Rapor PDF'inin 5 dakikalık adresi. Her istek sunucuda denetime yazılır: yalnız düğmeyle istenir, saklanmaz.
  /// 404 `sonuc.rapor_yok`: rapor kaldırılmış.
  Future<ApiResult<Uri>> reportUrl(String id) async {
    final r = await _live.get(
      LiveEndpoints.examResultReport(id),
      parse: (d) => Uri.tryParse((Json.map(d)['adres'] ?? '').toString()),
    );
    return switch (r) {
      Success(:final data?) when data.scheme == 'https' && data.host.isNotEmpty => Success(data),
      Success() => const Failure(ParseException('adres yok')),
      Failure(:final error) => Failure(error),
    };
  }
}
