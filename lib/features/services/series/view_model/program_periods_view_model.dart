import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/repositories/facility_repository.dart';

/// "Diğer dönemler": aynı kursun satıştaki diğer dönemleri (`programlar/{id}/seri`). Seri yoksa ya da liste boşsa
/// bölüm çizilmez; hata da bölümü gizler (detayın asıl içeriği değil).
class ProgramPeriodsViewModel extends LoadableViewModel<List<ProgramPeriod>> {
  ProgramPeriodsViewModel(this._repo, this.programId);

  final FacilityRepository _repo;
  final String programId;

  List<ProgramPeriod> get periods => state.dataOrNull ?? const [];

  @override
  Object? get memoKey => programId;

  @override
  Future<ApiResult<List<ProgramPeriod>>> fetch() => _repo.programSeries(programId);

  @override
  bool isEmpty(List<ProgramPeriod> data) => data.isEmpty;
}
