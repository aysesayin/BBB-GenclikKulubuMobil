import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/opportunities/claim.dart';
import '../../../data/models/opportunities/opportunity.dart';
import '../../../data/repositories/opportunity_repository.dart';

/// Yapışkan CTA'nın durumu. [atCounter]: kasada QR'lı fırsat (karar 0010) — kod alınmaz, yetkilinin QR'ı okutulur.
enum ClaimCta { available, atCounter, claimed, ineligible, soldOut, expired }

/// C2 · Fırsat detayı: favori (iyimser), akordeon, yakalama.
class OpportunityDetailViewModel extends LoadableViewModel<OpportunityDetail> {
  /// [counterScan]: kasada QR'lı fırsatta kod yerine "Kasada QR'ı okut" (canlı sözleşme, karar 0010; canlıda `talep`
  /// 422 `firsat.qr_ile_kullanilir` döner). Mock verisi eski "QR bileti" akışını gösterir; verilmezse yalnız canlıda.
  ///
  /// [bySlug]: [id] sitedeki adresin slug'ıdır (`/firsatlar/{slug}`: bildirim, favori, içerik bağlantısı); işlemler
  /// detay gelince fırsatın kimliğiyle ([opportunityId]) yapılır.
  OpportunityDetailViewModel(this._repo, this.id, {this.bySlug = false, DateTime Function()? clock, bool? counterScan})
    : _now = clock ?? DateTime.now,
      _counterScan = counterScan ?? ApiConfig.isLive;

  final OpportunityRepository _repo;
  final String id;
  final bool bySlug;

  /// Fırsatın kimliği: slug ile açılınca detaydan, yoksa [id].
  String get opportunityId => bySlug ? (detail?.summary.id ?? id) : id;
  final DateTime Function() _now;
  final bool _counterScan;

  bool? _favorite;
  bool _claiming = false;
  bool get claiming => _claiming;

  ClaimResult? _claim;

  /// Bu oturumda yakalanan kod (CTA → "Kodumu göster").
  ClaimResult? get claim => _claim;

  /// Açık akordeon bölümü (-1 → hepsi kapalı). Tasarımda ilk bölüm açık gelir.
  int _expanded = 0;
  int get expanded => _expanded;

  @override
  Object? get memoKey => bySlug ? 'slug:$id' : id;

  @override
  Future<ApiResult<OpportunityDetail>> fetch() => bySlug ? _repo.detailBySlug(id) : _repo.detail(id);

  OpportunityDetail? get detail => state.dataOrNull;

  bool get isFavorite => _favorite ?? detail?.summary.isFavorite ?? false;

  ClaimCta get cta {
    final d = detail;
    if (d == null) return ClaimCta.available;
    if (_claim != null || d.isClaimed) return ClaimCta.claimed;
    // Sitedeki gibi önce tükendi: tükenen fırsatta sunucu kişiyi "uygun değil" de sayabilir.
    if (d.soldOut) return ClaimCta.soldOut;
    if (!d.eligible) return ClaimCta.ineligible;
    if (d.summary.isExpired(_now())) return ClaimCta.expired;
    if (_counterScan && d.summary.claimType == ClaimType.qr) return ClaimCta.atCounter;
    return ClaimCta.available;
  }

  /// Süresiz fırsatta null.
  int? daysLeft() => detail?.summary.daysLeft(_now());
  bool get endingSoon => detail?.summary.isEndingSoon(_now()) ?? false;

  void toggleSection(int i) {
    _expanded = _expanded == i ? -1 : i;
    notify();
  }

  Future<AppException?> toggleFavorite() async {
    if (detail == null) return null;
    final value = !isFavorite;
    _favorite = value;
    notify();
    final r = await _repo.setFavorite(opportunityId, value: value);
    if (r case Failure(:final error)) {
      _favorite = !value;
      notify();
      return error;
    }
    return null;
  }

  /// Alttaki ilgili kartların (iş ortağının diğerleri, benzerler) iyimser favori durumu.
  final _related = <String, bool>{};

  bool isRelatedFavorite(Opportunity o) => _related[o.id] ?? o.isFavorite;

  /// İlgili kartın kalbi: önce arayüz, hata olursa geri alınır ve hata döner.
  Future<AppException?> toggleRelatedFavorite(Opportunity o) async {
    final value = !isRelatedFavorite(o);
    _related[o.id] = value;
    notify();
    final r = await _repo.setFavorite(o.id, value: value);
    if (isDisposed) return null;
    if (r case Failure(:final error)) {
      _related[o.id] = !value;
      notify();
      return error;
    }
    return null;
  }

  /// Kodu üretir. Görünüm başarıda Yakalandı ekranına geçer, hatada mesaj gösterir.
  Future<ApiResult<ClaimResult>> claimNow() async {
    if (_claiming) return const Failure(CancelledException());
    _claiming = true;
    notify();
    final r = await _repo.claim(opportunityId);
    if (isDisposed) return r;
    if (r case Success(:final data)) _claim = data;
    _claiming = false;
    notify();
    return r;
  }
}
