import '../../core/network/api_result.dart';
import '../../core/storage/cache_store.dart';
import '../models/content/page_slider.dart';
import '../models/content/site_content.dart';
import '../models/profile/support.dart';
import '../services/content_service.dart';

abstract interface class ContentRepository {
  Future<ApiResult<List<FaqItem>>> faq({FaqCategory? category});

  /// SSS kategorileri (ad + sıra panelden). Uç yoksa (404, eski sunucu) ya da düşerse boş liste: SSS sayfası düz
  /// listeye döner, kullanıcıya hata gösterilmez.
  Future<List<FaqCategoryInfo>> faqCategories();
  Future<ApiResult<List<SiteBanner>>> banners();

  /// Sayfanın üstündeki slider ([path]: `SliderPaths`); atanmamışsa null.
  Future<ApiResult<PageSlider?>> pageSlider(String path);
  Future<ApiResult<List<NewsItem>>> news({NewsKind kind = NewsKind.news, String? category, int offset = 0, int limit = 20});
  Future<ApiResult<List<ContentCategory>>> newsCategories(NewsKind kind);
  Future<ApiResult<ContentPage>> page(String slug);
  Future<ApiResult<Set<String>>> activeLanguages();

  /// [screen] ekranında şimdi gösterilecek popup: öncelik sırasında kitleye ve sıklığa uyan ilk öğe; yoksa null.
  Future<SitePopup?> popupFor(String screen, {required bool signedIn});

  /// Popup gösterildi / kapatıldı (sıklık kaydı cihazda).
  Future<void> markPopupShown(String id);
  Future<void> markPopupClosed(String id);

  /// Kapatılabilir banner kapatıldı (bir daha gösterilmez).
  bool isBannerDismissed(String id);
  Future<void> dismissBanner(String id);
}

/// Sıklık kaydı ve kapatılan bannerlar kullanıcı verisi değildir: `user.` öneki yok (çıkışta silinmez), sunucuya
/// gönderilmez (backend `docs/entegrasyon/mobil-popup.md` §2).
class ContentRepositoryImpl implements ContentRepository {
  ContentRepositoryImpl(this._service, this._cache, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final ContentService _service;
  final CacheStore _cache;
  final DateTime Function() _now;

  static const popupKey = 'content.popup.log', bannerKey = 'content.banner.dismissed';

  /// HER_ZIYARET: uygulama oturumu başına bir kez (bellekte).
  static final _shownThisRun = <String>{};

  @override
  Future<ApiResult<List<FaqItem>>> faq({FaqCategory? category}) => _service.faq(category: category);

  @override
  Future<List<FaqCategoryInfo>> faqCategories() async => switch (await _service.faqCategories()) {
    Success(:final data) => data,
    Failure(:final cached) => cached ?? const <FaqCategoryInfo>[],
  };

  @override
  Future<ApiResult<List<SiteBanner>>> banners() async {
    final r = await _service.banners();
    return r.map((list) => list.where((b) => !b.dismissible || !isBannerDismissed(b.id)).toList());
  }

  @override
  Future<ApiResult<PageSlider?>> pageSlider(String path) => _service.pageSlider(path);

  @override
  Future<ApiResult<List<NewsItem>>> news({NewsKind kind = NewsKind.news, String? category, int offset = 0, int limit = 20}) =>
      _service.news(kind: kind, category: category, offset: offset, limit: limit);

  @override
  Future<ApiResult<List<ContentCategory>>> newsCategories(NewsKind kind) => _service.newsCategories(kind);

  @override
  Future<ApiResult<ContentPage>> page(String slug) => _service.page(slug);

  @override
  Future<ApiResult<Set<String>>> activeLanguages() => _service.activeLanguages();

  @override
  Future<SitePopup?> popupFor(String screen, {required bool signedIn}) async {
    final r = await _service.popups(screen);
    for (final p in r.dataOrNull ?? const <SitePopup>[]) {
      final audienceOk = switch (p.audience) {
        PopupAudience.everyone => true,
        PopupAudience.guest => !signedIn,
        PopupAudience.member => signedIn,
      };
      if (audienceOk && isDue(p)) return p;
    }
    return null;
  }

  /// Site kuralı (`utils/popup.ts`): çizilebilir, bu uygulama oturumunda gösterilmemiş ve sıklığa uyan. HER_ZIYARET
  /// her uygulama oturumunda, GUNDE_BIR aynı yerel günde bir, BIR_KEZ cihazda bir kez, KAPATINCA_N_GUN kapatıldıktan
  /// sonra N gün gösterilmez.
  bool isDue(SitePopup p) {
    if (!drawable(p) || _shownThisRun.contains(p.id)) return false;
    final log = _log[p.id];
    final shown = _time(log?['sonGosterim']), closed = _time(log?['kapatma']);
    final now = _now();
    return switch (p.frequency) {
      PopupFrequency.everyVisit => true,
      PopupFrequency.oncePerDay => shown == null || !_sameDay(shown, now),
      PopupFrequency.once => shown == null,
      PopupFrequency.hideDaysAfterClose => closed == null || now.difference(closed) >= Duration(days: p.frequencyDays.clamp(1, 365)),
    };
  }

  /// Biçimin gerektirdiği alan dolu mu (bozuk kayıt boş kutu çizmesin).
  static bool drawable(SitePopup p) =>
      p.format == PopupFormat.image ? p.imageUrl != null : (p.title != null || p.html != null || p.imageUrl != null);

  @override
  Future<void> markPopupShown(String id) {
    _shownThisRun.add(id);
    return _write(id, 'sonGosterim');
  }

  @override
  Future<void> markPopupClosed(String id) => _write(id, 'kapatma');

  @override
  bool isBannerDismissed(String id) => _cache.readList(bannerKey).contains(id);

  @override
  Future<void> dismissBanner(String id) {
    final ids = [..._cache.readList(bannerKey).where((e) => e != id), id];
    // Site gibi en son kapatılan 20 kimlik.
    return _cache.writeList(bannerKey, ids.length > 20 ? ids.sublist(ids.length - 20) : ids);
  }

  Map<String, dynamic> get _log => _cache.readJson(popupKey) ?? const {};

  /// Site ile aynı üst sınır: en son dokunulan 50 kayıt tutulur.
  static const maxLog = 50;

  Future<void> _write(String id, String field) {
    final log = {..._log};
    log[id] = {...?(log[id] as Map?)?.cast<String, dynamic>(), field: _now().millisecondsSinceEpoch};
    int last(Object? e) => e is Map ? [e['sonGosterim'], e['kapatma']].whereType<num>().fold(0, (a, b) => a > b ? a : b.toInt()) : 0;
    final ids = log.keys.toList()..sort((a, b) => last(log[b]).compareTo(last(log[a])));
    return _cache.writeJson(popupKey, {for (final k in ids.take(maxLog)) k: log[k]});
  }

  static DateTime? _time(Object? ms) => ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Testler arası bellek kaydını sıfırlar.
  static void resetRunForTest() => _shownThisRun.clear();
}
