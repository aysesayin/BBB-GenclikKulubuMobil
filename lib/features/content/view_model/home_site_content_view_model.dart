import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/repositories/content_repository.dart';

/// Ana sayfa bannerları (`icerik/bannerlar?yol=/`): şeritler üstte, görseller altında; kapatılan banner bir daha gelmez.
class HomeBannersViewModel extends BaseViewModel {
  HomeBannersViewModel(this._repo);

  final ContentRepository _repo;

  /// Site ile aynı üst sınır.
  static const maxBanners = 6;

  List<SiteBanner> _banners = const [];
  List<SiteBanner> get strips => _banners.where((b) => b.kind == SiteBannerKind.strip).toList();

  /// Şerit bölgeleri (site `seritBolgeleri`): ekranın üstündeki bölgede önce [hidingStrips] (GIZLENIR), sonra
  /// [fixedStrips] (SABIT); [scrollingStrips] (KAYAR) içerikle kayar. Her bölgede panel sırası korunur.
  List<SiteBanner> get hidingStrips => _stripsBy(SiteBannerScroll.hides);
  List<SiteBanner> get fixedStrips => _stripsBy(SiteBannerScroll.fixed);
  List<SiteBanner> get scrollingStrips => _stripsBy(SiteBannerScroll.scrolls);

  List<SiteBanner> _stripsBy(SiteBannerScroll scroll) => strips.where((b) => b.scroll == scroll).toList();
  List<SiteBanner> get images => _banners.where((b) => b.kind == SiteBannerKind.image).toList();

  Future<void> load() async {
    final r = await _repo.banners();
    if (isDisposed) return;
    // Hata: hiçbir şey çizilmez (eski liste korunur).
    if (r case Success(:final data)) _banners = data.take(maxBanners).toList();
    notify();
  }

  Future<void> dismiss(SiteBanner banner) async {
    _banners = _banners.where((b) => b.id != banner.id).toList();
    notify();
    await _repo.dismissBanner(banner.id);
  }
}

/// Ana sayfadaki son haberler (en çok [limit]); boşsa ya da hatada bölüm çizilmez.
class HomeNewsViewModel extends LoadableViewModel<List<NewsItem>> {
  HomeNewsViewModel(this._repo);

  final ContentRepository _repo;

  static const limit = 3;

  /// Ana sayfa yeniden kurulunca (giriş, sekme kabuğu) son haberler beklemeden çizilir.
  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<NewsItem>>> fetch() => _repo.news(limit: limit);

  @override
  bool isEmpty(List<NewsItem> data) => data.isEmpty;
}
