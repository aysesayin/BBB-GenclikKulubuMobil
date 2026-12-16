import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../data/repositories/facility_repository.dart';

/// H4 · Tenis: özel ders, açık/kapalı/toprak kort, yetişkin kursu, takım akademisi, pickleball, kort kirası.
class TennisViewModel extends LoadableViewModel<List<TennisProduct>> {
  TennisViewModel(this._repo);

  final FacilityRepository _repo;

  @override
  Object? get memoKey => '';

  /// Uygulama yeniden açıldıysa diskteki son liste hemen çizilir (boş liste iskeleti bekletir).
  @override
  List<TennisProduct>? savedData() => switch (_repo.cachedTennisProducts()) {
        final List<TennisProduct> saved when saved.isNotEmpty => saved,
        _ => null,
      };

  @override
  Future<ApiResult<List<TennisProduct>>> fetch() => _repo.tennisProducts();

  /// Yaşa bağlı ürün var mı: yoksa (canlıda ürünlerin yaş grubu yok) yaş süzgeci hiçbir şeyi değiştirmez, çizilmez.
  bool get hasAgeGroups => (state.dataOrPrevious ?? const <TennisProduct>[]).any((p) => p.ageGroupIds.isNotEmpty);

  @override
  bool isEmpty(List<TennisProduct> data) => data.isEmpty;

  /// Yaş grubuna uygun ürünler (ürünün yaş listesi boşsa herkese açık).
  List<TennisProduct> visible(String? ageGroupId) => [
        for (final p in state.dataOrPrevious ?? const <TennisProduct>[])
          if (ageGroupId == null || p.ageGroupIds.isEmpty || p.ageGroupIds.contains(ageGroupId)) p,
      ];
}
