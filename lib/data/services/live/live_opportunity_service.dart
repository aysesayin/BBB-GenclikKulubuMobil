import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/cache_store.dart';
import '../../models/opportunities/claim.dart';
import '../../models/opportunities/counter_use.dart';
import '../../models/opportunities/opportunity.dart';
import '../../models/profile/favorite.dart';
import '../favorite_service.dart';
import '../opportunity_service.dart';
import 'live_favorite_service.dart';
import 'mappers/opportunity_mappers.dart';

/// Konum okuyucu: (enlem, boylam); izin ya da konum yoksa null.
typedef LocationLookup = Future<(double, double)?> Function();

/// Canlı fırsatlar, web sitesiyle aynı uçlar:
/// - `firsatlar?kategori=&siralama=&enlem=&boylam=&sayfa=&boyut=&favoriler=&ara=` (konum yalnız mesafe için gönderilir,
///   saklanmaz; `favoriler=true` oturumdaki kişinin favorileri, oturumsuz boş liste; `ara` başlıkta ya da iş ortağı
///   adında geçen metin),
/// - `firsatlar/kategoriler`, `firsatlar/{id}` ve `firsatlar/slug/{slug}` (uygunluk, aktif kod ve `favorideMi` oturum
///   açıkken gelir), `firsatlar/{id}/talep` (`Idempotency-Key`), `firsatlarim`.
///
/// - `firsatlar/okut` (kasada QR, karar 0010; `buanKazanim` kazanımı `buan/kutlamalar`'da kutlanır).
///
/// Favoriler hesapta (web `docs/entegrasyon/mobil-firsat.md`): aç/kapa ortak favori servisiyle `POST favori
/// {hedefTipi: FIRSAT, hedefId}`, durum `favorideMi`'den. Eski sürümün cihazdaki listesi ([favoritesKey]) girişte bir kez
/// hesaba taşınır (`OpportunityFavoriteMigration`).
class LiveOpportunityService extends OpportunityService {
  LiveOpportunityService(
    super.live, {
    required CacheStore cache,
    FavoriteService? favorites,
    LocationLookup? location,
    LocationLookup? askLocation,
  }) : _live = live,
       _cache = cache,
       _favoriteService = favorites ?? LiveFavoriteService(live),
       _location = location ?? _noLocation,
       _askLocation = askLocation ?? location ?? _noLocation;

  final DioClient _live;
  final CacheStore _cache;
  final FavoriteService _favoriteService;

  /// İzin önceden verilmişse konum (izin sormaz): kartlarda ve şubede mesafe için.
  final LocationLookup _location;

  /// "Yakınımda" seçilince: gerekirse izin ister.
  final LocationLookup _askLocation;

  static Future<(double, double)?> _noLocation() async => null;

  /// Eski sürümün cihazda tuttuğu favori fırsat kimlikleri; yalnız geçiş okur ve siler.
  static const favoritesKey = 'opportunities.favorites';

  /// Fırsatlarım tek istekte en çok bu kadar kayda bakar (sunucunun sayfa üst sınırı).
  static const favoritesPageSize = 100;

  /// Talep sonucundaki bilete marka / başlık / logo için açılan detayların özeti.
  final _seen = <String, Opportunity>{};

  /// Cihazdaki eski favori listesi (geçiş bekleyen kimlikler).
  List<String> get legacyFavorites => _cache.readList(favoritesKey);

  /// Geçişte kalan kimlikleri yazar; boşsa kaydı siler.
  Future<void> writeLegacyFavorites(List<String> ids) => ids.isEmpty ? _cache.remove(favoritesKey) : _cache.writeList(favoritesKey, ids);

  /// Hesaptaki favori fırsat kimlikleri (`favorilerim?hedefTipi=FIRSAT`; yayından kalkanlar dahil).
  Future<ApiResult<Set<String>>> favoriteIds() => _favoriteService.targetIds(FavoriteType.opportunity);

  /// Aç/kapa → yeni durum (true = favoride). 404 `favori.hedef_bulunamadi`: fırsat yayında değil ya da bilinmiyor.
  Future<ApiResult<bool>> toggleFavorite(String id) => _favoriteService.toggle(FavoriteType.opportunity, id);

  static String _sort(OpportunityFilter? f) => switch (f) {
    OpportunityFilter.popular => 'POPULER',
    OpportunityFilter.newest => 'YENI',
    OpportunityFilter.ending => 'BITIS',
    OpportunityFilter.nearby => 'YAKIN',
    OpportunityFilter.favorites || null => 'ONERILEN',
  };

  static Map<String, dynamic> _at((double, double)? p) => p == null ? const {} : {'enlem': p.$1, 'boylam': p.$2};

  @override
  Future<ApiResult<List<Opportunity>>> list({
    String? category,
    OpportunityFilter? filter,
    String? search,
    int page = 1,
    int pageSize = 20,
  }) async {
    // "Yakınımda" konumsuz olmaz (sunucu `firsat.konum_gerekli` döner); diğer sıralamalarda konum varsa mesafe yazılır.
    final here = filter == OpportunityFilter.nearby ? await _askLocation() : await _location();
    final base = <String, dynamic>{
      'kategori': ?category,
      'siralama': _sort(filter),
      'sayfa': page,
      'boyut': pageSize,
      if (filter == OpportunityFilter.favorites) 'favoriler': true,
      'ara': ?search,
    };
    return _live.get(
      LiveEndpoints.opportunities,
      query: {...base, ..._at(here)},
      parse: (d) => Json.list(d, OpportunityMappers.summary),
      // Yalnız ilk sayfa çevrimdışı için saklanır (arama saklanmaz); konum anahtara girmez. Kişiye özel alanlar (favori, kalan hak)
      // çıkışta silinen API önbelleğinde.
      cacheKey: page == 1 && search == null ? 'opportunities' : null,
      cacheQuery: base,
    );
  }

  @override
  Future<ApiResult<List<OpportunityCategory>>> categories() =>
      _live.get(LiveEndpoints.opportunityCategories, parse: OpportunityMappers.categories, cacheKey: 'opportunities.categories');

  @override
  Future<ApiResult<OpportunityDetail>> detail(String id) async {
    final r = await _live.get(
      LiveEndpoints.opportunity(id),
      query: _at(await _location()),
      parse: (d) => OpportunityMappers.detail(Json.map(d)),
      cacheKey: 'opportunity.$id',
      cacheQuery: const {},
    );
    if (r case Success(:final data)) _seen[id] = data.summary;
    return r;
  }

  /// Sitedeki adresle (`/firsatlar/{slug}`) detay; yanıt kimlikle detayla aynı.
  @override
  Future<ApiResult<OpportunityDetail>> detailBySlug(String slug) async {
    final r = await _live.get(
      LiveEndpoints.opportunityBySlug(slug),
      query: _at(await _location()),
      parse: (d) => OpportunityMappers.detail(Json.map(d)),
      cacheKey: 'opportunity.slug.$slug',
      cacheQuery: const {},
    );
    if (r case Success(:final data)) _seen[data.summary.id] = data.summary;
    return r;
  }

  /// Sunucu aç/kapa yapar: istenen duruma bir aç/kapa getirir. Sunucuda durum farklıysa (başka cihazda değişmiş, ilk
  /// aç/kapa ters yöne gitti) bir kez daha çevrilir; yine tutmazsa son durum [ConflictException] ile bildirilir.
  @override
  Future<ApiResult<void>> setFavorite(String id, {required bool value}) async {
    var r = await toggleFavorite(id);
    if (r case Success(:final data) when data != value) r = await toggleFavorite(id);
    return switch (r) {
      Success(:final data) when data == value => const Success(null),
      Success() => const Failure(ConflictException()),
      Failure(:final error) => Failure(error),
    };
  }

  /// Stok bitti, kişi başı sınır doldu, yaş uygun değil, süre dışı → 422 ([ValidationException], sunucu mesajıyla).
  @override
  Future<ApiResult<ClaimResult>> claim(String id, {required String idempotencyKey}) async {
    final about = _seen[id] ?? (await detail(id)).dataOrNull?.summary;
    return _live.post(
      LiveEndpoints.opportunityClaim(id),
      headers: {'Idempotency-Key': idempotencyKey},
      parse: (d) => OpportunityMappers.claim(Json.map(d), about: about),
    );
  }

  /// Kasada okutma: 422 `firsat.qr_gecersiz` / `qr_suresi_doldu` / `qr_belirsiz` / stok-limit-yaş kuralları,
  /// 429 çok deneme, 503 `firsat.qr_kapali` → [AppException] (sunucu mesajıyla). `tekrarMi` çift okutmada güvenli.
  @override
  Future<ApiResult<CounterUse>> redeemAtCounter(CounterCode code) =>
      _live.post(LiveEndpoints.opportunityRedeem, body: code.toJson(), parse: (d) => OpportunityMappers.counterUse(Json.map(d)));

  /// Fırsatlarım: bütün durumlar tek çağrıda (sekme sayaçları için); çevrimdışı da açılsın diye önbellekli.
  @override
  Future<ApiResult<List<WalletItem>>> mine() =>
      _live.get(LiveEndpoints.myOpportunities, query: _mineQuery, parse: _walletItems, cacheKey: 'opportunities.mine');

  @override
  List<WalletItem>? cachedMine() => _live.cached('opportunities.mine', query: _mineQuery, parse: _walletItems);

  static const _mineQuery = {'sayfa': 1, 'boyut': favoritesPageSize};

  static List<WalletItem> _walletItems(Object? d) => Json.list(d, OpportunityMappers.walletItem);
}
