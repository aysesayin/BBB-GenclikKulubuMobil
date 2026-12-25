import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/content/page_slider.dart';
import '../models/content/site_content.dart';
import '../models/profile/support.dart';

/// Panelden yönetilen site içeriği: SSS, popup, banner, haber/duyuru, içerik sayfası, etkin diller.
/// Mock sözleşmesinde yalnız SSS kategorileri var ([client] verilirse `content.faq.categories.json`); öbür listeler boş
/// döner (bölümler çizilmez), sayfa bulunamaz. Canlıda [LiveContentService].
class ContentService {
  const ContentService([this._client]);

  final DioClient? _client;

  /// [category] null → yayındaki bütün sorular.
  Future<ApiResult<List<FaqItem>>> faq({FaqCategory? category}) async => const Success(<FaqItem>[]);

  /// SSS kategorileri (ad + sıra panelden); adı boş olan düşer, sıraya dizilir.
  Future<ApiResult<List<FaqCategoryInfo>>> faqCategories() async => switch (_client) {
    final c? => c.get(
      ApiEndpoints.faqCategories,
      parse: (d) => FaqCategoryInfo.normalize(Json.list(d, FaqCategoryInfo.fromJson)),
      cacheKey: 'content.faq.categories',
    ),
    null => const Success(<FaqCategoryInfo>[]),
  };

  /// [screen]: mobil ekran key'i (`anasayfa`, `buan`); öncelik sırasıyla.
  Future<ApiResult<List<SitePopup>>> popups(String screen) async => const Success(<SitePopup>[]);

  /// Ana sayfa bannerları (şerit + görsel), sırasıyla.
  Future<ApiResult<List<SiteBanner>>> banners() async => const Success(<SiteBanner>[]);

  /// Sayfanın üstündeki slider; [path] sitedeki adres (`SliderPaths`). Atanmış slider yoksa null.
  Future<ApiResult<PageSlider?>> pageSlider(String path) async => const Success(null);

  Future<ApiResult<List<NewsItem>>> news({NewsKind kind = NewsKind.news, String? category, int offset = 0, int limit = 20}) async =>
      const Success(<NewsItem>[]);

  Future<ApiResult<List<ContentCategory>>> newsCategories(NewsKind kind) async => const Success(<ContentCategory>[]);

  Future<ApiResult<ContentPage>> page(String slug) async => const Failure(NotFoundException(code: 'icerik.bulunamadi'));

  /// Sunucuda etkin dil kodları; bilinmiyorsa (uç yok/düştü) boş küme.
  Future<ApiResult<Set<String>>> activeLanguages() async => const Success(<String>{});
}
