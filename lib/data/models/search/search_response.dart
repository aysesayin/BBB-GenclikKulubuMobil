import 'search_result.dart';

/// Arama grup kodları (sunucunun sırası). Canlı `GET arama` bu kodlarla gruplar; bilinmeyen kod yok sayılır.
abstract final class SearchCategories {
  static const facility = 'tesis';
  static const pool = 'havuz';
  static const sportsSchool = 'spor-okulu';
  static const tennis = 'tenis';
  static const event = 'etkinlik';
  static const news = 'haber';
  static const announcement = 'duyuru';
  static const page = 'sayfa';
  static const faq = 'sss';
  static const opportunity = 'firsat';

  static const all = [facility, pool, sportsSchool, tennis, event, news, announcement, page, faq, opportunity];

  static bool isKnown(String code) => all.contains(code);

  /// Mock (ve eski) sonuçlarda grup kodu türden türetilir.
  static String of(SearchResult r) => r.category.isNotEmpty
      ? r.category
      : switch (r.type) {
          SearchResultType.opportunity || SearchResultType.reward => opportunity,
          SearchResultType.event => event,
          SearchResultType.place => facility,
          SearchResultType.program => sportsSchool,
          SearchResultType.news => news,
          SearchResultType.announcement => announcement,
          SearchResultType.page => page,
          SearchResultType.faq => faq,
        };
}

/// Bir arama grubu: [total] sayfalamadan bağımsız eşleşme sayısı (sekme rozeti).
class SearchGroupData {
  const SearchGroupData({required this.category, required this.total, required this.items});

  final String category;
  final int total;
  final List<SearchResult> items;
}

/// `GET arama` yanıtı: gruplar sunucunun sırasıyla, boş grup yok.
class SearchResponse {
  const SearchResponse({required this.groups});

  final List<SearchGroupData> groups;

  int get total => groups.fold(0, (a, g) => a + g.total);

  List<SearchResult> get items => [for (final g in groups) ...g.items];

  static const empty = SearchResponse(groups: []);
}
