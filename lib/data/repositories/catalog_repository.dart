import '../../core/network/api_result.dart';
import '../models/catalog/catalog.dart';
import '../services/catalog_service.dart';

abstract interface class CatalogRepository {
  Future<ApiResult<List<ProgramLesson>>> lessons(String programId);
  Future<ApiResult<TrainerProfile>> trainer(String id);
  Future<ApiResult<List<CalendarDay>>> calendar({required DateTime date});
}

class CatalogRepositoryImpl implements CatalogRepository {
  CatalogRepositoryImpl(this._service);

  final CatalogService _service;

  @override
  Future<ApiResult<List<ProgramLesson>>> lessons(String programId) => _service.lessons(programId);

  @override
  Future<ApiResult<TrainerProfile>> trainer(String id) => _service.trainer(id);

  @override
  Future<ApiResult<List<CalendarDay>>> calendar({required DateTime date}) => _service.calendar(date: date);
}
