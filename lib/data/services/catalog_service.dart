import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/catalog/catalog.dart';

/// Katalog: program dersleri, eğitmen profili, genel takvim. Mock sözleşmesinde karşılığı yok → `live.yok`
/// (genel hata ekranı); canlı uyarlayıcı `LiveCatalogService`.
class CatalogService {
  // ignore: avoid_unused_constructor_parameters
  CatalogService(DioClient client);

  Future<ApiResult<List<ProgramLesson>>> lessons(String programId) async => const Failure(UnavailableException());

  Future<ApiResult<TrainerProfile>> trainer(String id) async => const Failure(UnavailableException());

  /// [date] çevresindeki pencere (panel ayarı; varsayılan 3 gün önce + 3 gün sonra).
  Future<ApiResult<List<CalendarDay>>> calendar({required DateTime date}) async => const Failure(UnavailableException());
}
