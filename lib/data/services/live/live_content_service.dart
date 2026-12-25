import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/content/page_slider.dart';
import '../../models/content/site_content.dart';
import '../../models/profile/support.dart';
import '../content_service.dart';
import 'mappers/site_content_mappers.dart';

/// Canlı site içeriği (hepsi anonim, site ile aynı uçlar): `icerik/sss` (+ `icerik/sss/kategoriler`), `icerik/popuplar` (platform MOBIL, ekran
/// key'i `ekran:<ad>`), `icerik/bannerlar` (ana sayfa yolu `/`), `icerik/haberler|duyurular`, `icerik/kategoriler`,
/// `icerik/sayfa/{slug}`, `diller?aktifMi=true`. `dil` verilmez (sunucu `Accept-Language`'tan okur); önbellek anahtarı
/// dili içerir, dil değişince eski dilin metni gösterilmez.
class LiveContentService extends ContentService {
  const LiveContentService(this._live, {required String Function() language}) : _language = language;

  final DioClient _live;
  final String Function() _language;

  Map<String, dynamic> _cq([Map<String, dynamic> extra = const {}]) => {...extra, 'dil': _language()};

  @override
  Future<ApiResult<List<FaqItem>>> faq({FaqCategory? category}) {
    final q = {if (category != null) 'kategori': category.code};
    return _live.get(
      LiveEndpoints.faq,
      query: q,
      parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.faq(j)],
      cacheKey: 'content.faq',
      cacheQuery: _cq(q),
    );
  }

  /// `GET icerik/sss/kategoriler`. Uç henüz yayında olmayan sunucuda 404 döner: hata olduğu gibi iletilir, depo düz
  /// listeye döner (kullanıcıya hata gösterilmez).
  @override
  Future<ApiResult<List<FaqCategoryInfo>>> faqCategories() => _live.get(
    LiveEndpoints.faqCategories,
    parse: SiteContentMappers.faqCategories,
    cacheKey: 'content.faq.categories',
    cacheQuery: _cq(),
  );

  @override
  Future<ApiResult<List<SitePopup>>> popups(String screen) => _live.get(
    LiveEndpoints.popups,
    query: {'yol': 'ekran:$screen', 'platform': 'MOBIL'},
    parse: (d) => Json.list(d, SiteContentMappers.popup).where((p) => p.id.isNotEmpty).toList(),
  );

  @override
  Future<ApiResult<List<SiteBanner>>> banners() => _live.get(
    LiveEndpoints.banners,
    query: const {'yol': '/'},
    parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.banner(j)],
    cacheKey: 'content.banners',
    cacheQuery: _cq(),
  );

  /// 204 (atanmış slider yok) → null.
  @override
  Future<ApiResult<PageSlider?>> pageSlider(String path) {
    final q = {'yol': path, 'platform': 'MOBIL'};
    return _live.get(
      LiveEndpoints.pageSlider,
      query: q,
      parse: SiteContentMappers.pageSlider,
      cacheKey: 'content.slider',
      cacheQuery: _cq(q),
    );
  }

  @override
  Future<ApiResult<List<NewsItem>>> news({NewsKind kind = NewsKind.news, String? category, int offset = 0, int limit = 20}) {
    final q = {'limit': limit, if (offset > 0) 'atla': offset, if (category != null && category.isNotEmpty) 'kategori': category};
    return _live.get(
      kind == NewsKind.news ? LiveEndpoints.news : LiveEndpoints.announcements,
      query: q,
      parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.news(j)],
      cacheKey: 'content.${kind.name}',
      cacheQuery: _cq(q),
    );
  }

  @override
  Future<ApiResult<List<ContentCategory>>> newsCategories(NewsKind kind) => _live.get(
    LiveEndpoints.contentCategories,
    query: {'tip': kind.code},
    parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.category(j, kind)],
    cacheKey: 'content.categories',
    cacheQuery: _cq({'tip': kind.code}),
  );

  @override
  Future<ApiResult<ContentPage>> page(String slug) => _live.get(
    LiveEndpoints.page(Uri.encodeComponent(slug)),
    query: const {'platform': 'MOBIL'},
    parse: (d) => SiteContentMappers.page(Json.map(d), mediaUrl: LiveEndpoints.mediaUrl),
    cacheKey: 'content.page.$slug',
    cacheQuery: _cq(),
  );

  @override
  Future<ApiResult<Set<String>>> activeLanguages() async {
    final r = await _live.get(
      LiveEndpoints.languages,
      query: const {'aktifMi': true},
      parse: SiteContentMappers.languageCodes,
      cacheKey: 'content.languages',
    );
    return Success(r.dataOrNull ?? const <String>{});
  }
}
