import '../../core/network/api_result.dart';
import '../../core/storage/cache_store.dart';
import '../models/search/search_response.dart';
import '../models/search/search_result.dart';
import '../services/search_service.dart';

abstract interface class SearchRepository {
  Future<ApiResult<List<SearchResult>>> search(String query);

  /// Gruplu arama (bkz. [SearchService.grouped]).
  Future<ApiResult<SearchResponse>> grouped(String query, {String? category, int offset = 0, bool countAsPage = false});

  /// Sonuca dokunma (Arama raporu; arka planda, hata yutulur).
  Future<void> reportClick({required String query, required String category, bool countAsPage = false});

  /// Adres adıyla gelen programın kimliği (seans ekranı için). Program yoksa `NotFoundException`; bağlantı hatası
  /// olduğu gibi döner (ekran "bulunamadı" değil, bağlantı hatası gösterir).
  Future<ApiResult<String>> programIdForSlug(String slug);

  Future<ApiResult<List<String>>> popularTags();

  /// Bu oturumdaki son aramalar (en yeni başta).
  List<String> recentSearches();
  Future<List<String>> addRecent(String query);
  Future<List<String>> removeRecent(String query);
  Future<void> clearRecent();
}

/// Son aramalar yalnız bellekte ve kişi başına tutulur: sorgu metni kişi adı içerebilir, cihaza kalıcı yazılmaz
/// (backend `docs/entegrasyon/mobil-arama.md` §5). Başka kullanıcı oturum açınca liste sıfırlanır.
class SearchRepositoryImpl implements SearchRepository {
  SearchRepositoryImpl(this._service, CacheStore cache, {String? Function()? currentUserId}) : _userId = currentUserId {
    // Eski sürümün cihaza yazdığı liste silinir.
    if (cache.readList(_legacyKey).isNotEmpty) cache.remove(_legacyKey);
  }

  final SearchService _service;
  final String? Function()? _userId;

  static const _legacyKey = 'user.search.recent';

  // TODO(varsayım): Son arama sayısı üst sınırı 8.
  static const maxRecent = 8;

  List<String> _recent = const [];
  String? _owner;

  @override
  Future<ApiResult<List<SearchResult>>> search(String query) => _service.search(query);

  @override
  Future<ApiResult<SearchResponse>> grouped(String query, {String? category, int offset = 0, bool countAsPage = false}) =>
      _service.grouped(query, category: category, offset: offset, countAsPage: countAsPage);

  @override
  Future<void> reportClick({required String query, required String category, bool countAsPage = false}) async {
    try {
      await _service.reportClick(query: query, category: category, countAsPage: countAsPage);
    } on Object {
      // En iyi çaba: sayım yazılamasa da gezinme etkilenmez.
    }
  }

  @override
  Future<ApiResult<String>> programIdForSlug(String slug) => _service.programIdForSlug(slug);

  @override
  Future<ApiResult<List<String>>> popularTags() => _service.popular();

  List<String> get _current {
    final user = _userId?.call();
    if (user != _owner) {
      _owner = user;
      _recent = const [];
    }
    return _recent;
  }

  @override
  List<String> recentSearches() => _current;

  @override
  Future<List<String>> addRecent(String query) async {
    final q = query.trim();
    if (q.isEmpty) return recentSearches();
    _recent = [q, ..._current.where((e) => e.toLowerCase() != q.toLowerCase())].take(maxRecent).toList();
    return _recent;
  }

  @override
  Future<List<String>> removeRecent(String query) async {
    _recent = _current.where((e) => e != query).toList();
    return _recent;
  }

  @override
  Future<void> clearRecent() async => _recent = const [];
}
