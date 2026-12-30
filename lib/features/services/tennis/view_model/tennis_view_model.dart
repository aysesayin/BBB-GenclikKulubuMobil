import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Tesisin tenis programları (sayfadaki kart): [id] boşsa tesis bilinmiyor ("Diğer kortlar").
typedef TennisPlace = ({String id, String name, String district, List<TennisProduct> items});

/// Sayfadaki süzgeç: hepsi, kort kiralama, dersler.
enum TennisFilter { all, courts, lessons }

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

  TennisFilter _filter = TennisFilter.all;

  void setFilter(TennisFilter value) {
    if (_filter == value) return;
    _filter = value;
    notifyListeners();
  }

  /// Hem kort hem ders varsa süzgeç çizilir; tek tür varken (canlıda bugün yalnız kort) hiçbir şeyi değiştirmez.
  bool hasFilter(String? ageGroupId) => visible(ageGroupId).map(isCourt).toSet().length > 1;

  /// Uygulanan süzgeç: yenilemeden ya da yaş seçiminden sonra tek tür kaldıysa hepsi.
  TennisFilter filter(String? ageGroupId) => hasFilter(ageGroupId) ? _filter : TennisFilter.all;

  /// Kort kiralama mı (değilse ders)? Sunucu listede kategori tipini vermiyor: kategori adına bakılır, önce ders
  /// ("Kort Tenis Özel Ders" de derstir). Ad tanınmazsa (çevrilmiş kategori) seansla satılan korttur.
  static bool isCourt(TennisProduct p) {
    final text = trLower(p.category.isEmpty ? p.name : p.category);
    if (_lessonWords.any(text.contains)) return false;
    return _courtWords.any(text.contains) || p.sessionSale;
  }

  static const _lessonWords = ['ders', 'kurs', 'takım', 'alt yapı', 'altyapı', 'okul', 'akademi', 'pickleball'];
  static const _courtWords = ['kort', 'kira'];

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

  /// Süzgece uyan programlar tesislere göre: kaydı açık programı olan tesis önce; tesisi bilinmeyenler en sonda tek
  /// kartta.
  List<TennisPlace> places(String? ageGroupId) {
    final byId = <String, List<TennisProduct>>{};
    final filter = this.filter(ageGroupId);
    for (final p in visible(ageGroupId)) {
      if (filter != TennisFilter.all && isCourt(p) != (filter == TennisFilter.courts)) continue;
      byId.putIfAbsent(p.facilityId, () => []).add(p);
    }
    final places = [
      for (final MapEntry(key: id, value: items) in byId.entries)
        (
          id: id,
          name: id.isEmpty ? '' : items.first.facility,
          district: items.first.district,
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
