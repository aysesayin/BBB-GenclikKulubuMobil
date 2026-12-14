import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/content/site_content.dart';
import '../models/profile/support.dart';

/// Panelden yönetilen site içeriği: SSS, popup, banner, haber/duyuru, içerik sayfası, etkin diller.
/// Mock sözleşmesinde karşılığı yok: listeler boş döner (bölümler çizilmez), sayfa bulunamaz.
/// Canlıda [LiveContentService].
class ContentService {
  const ContentService();

  /// [category] null → yayındaki bütün sorular.
  Future<ApiResult<List<FaqItem>>> faq({FaqCategory? category}) async => const Success(<FaqItem>[]);

  /// [screen]: mobil ekran key'i (`anasayfa`, `buan`); öncelik sırasıyla.
  Future<ApiResult<List<SitePopup>>> popups(String screen) async => const Success(<SitePopup>[]);

  /// Ana sayfa bannerları (şerit + görsel), sırasıyla.
  Future<ApiResult<List<SiteBanner>>> banners() async => const Success(<SiteBanner>[]);

  Future<ApiResult<List<NewsItem>>> news({NewsKind kind = NewsKind.news, String? category, int offset = 0, int limit = 20}) async =>
      const Success(<NewsItem>[]);

  Future<ApiResult<List<ContentCategory>>> newsCategories(NewsKind kind) async => const Success(<ContentCategory>[]);

  Future<ApiResult<ContentPage>> page(String slug) async => const Failure(NotFoundException(code: 'icerik.bulunamadi'));

  /// Sunucuda etkin dil kodları; bilinmiyorsa (uç yok/düştü) boş küme.
  Future<ApiResult<Set<String>>> activeLanguages() async => const Success(<String>{});
}
