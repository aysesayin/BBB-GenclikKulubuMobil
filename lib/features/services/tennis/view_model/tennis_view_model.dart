import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Tesisin tenis programları (sayfadaki fotoğraflı kart): [id] boşsa tesis bilinmiyor ("Diğer kortlar").
typedef TennisPlace = ({String id, String name, String district, String? imageUrl, List<TennisProduct> items});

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

  /// Yaş grubuna uygun ürünler (ürünün yaş listesi boşsa herkese açık); önce başvurulabilenler, sonra açılacaklar,
  /// en sonda kapalılar (aynı durumda sunucu sırası korunur).
  List<TennisProduct> visible(String? ageGroupId) {
    final items = [
      for (final p in state.dataOrPrevious ?? const <TennisProduct>[])
        if (ageGroupId == null || p.ageGroupIds.isEmpty || p.ageGroupIds.contains(ageGroupId)) p,
    ];
    final order = {for (var i = 0; i < items.length; i++) items[i]: i};
    return items..sort((a, b) => switch (_rank(a).compareTo(_rank(b))) { 0 => order[a]!.compareTo(order[b]!), final c => c });
  }

  /// Tesislere göre kartlar: kaydı açık programı olan tesis önce; tesisi bilinmeyenler en sonda tek kartta.
  List<TennisPlace> places(String? ageGroupId) {
    final byId = <String, List<TennisProduct>>{};
    for (final p in visible(ageGroupId)) {
      byId.putIfAbsent(p.facilityId, () => []).add(p);
    }
    final places = [
      for (final MapEntry(key: id, value: items) in byId.entries)
        (
          id: id,
          name: id.isEmpty ? '' : items.first.facility,
          district: items.first.district,
          imageUrl: items.map((p) => p.facilityImageUrl).nonNulls.firstOrNull,
          items: items,
        ),
    ];
    int rank(TennisPlace t) => t.id.isEmpty ? 2 : (t.items.any((p) => p.open) ? 0 : 1);
    final order = {for (var i = 0; i < places.length; i++) places[i].id: i};
    return places..sort((a, b) => switch (rank(a).compareTo(rank(b))) { 0 => order[a.id]!.compareTo(order[b.id]!), final c => c });
  }

  static int _rank(TennisProduct p) {
    if (p.open) return 0;
    final code = p.registration?.code;
    if (code == RegistrationCode.notYetOpen) return 1;
    // Durumu bilinmeyen (mock sözleşmesi) açılacakların arkasında, kapalıların önünde.
    if (code == null || code == RegistrationCode.unknown) return 2;
    return 3;
  }
}
