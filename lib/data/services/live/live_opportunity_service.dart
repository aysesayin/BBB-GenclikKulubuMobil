import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/cache_store.dart';
import '../../models/opportunities/claim.dart';
import '../../models/opportunities/counter_use.dart';
import '../../models/opportunities/opportunity.dart';
import '../opportunity_service.dart';
import 'mappers/opportunity_mappers.dart';

/// Konum okuyucu: (enlem, boylam); izin ya da konum yoksa null.
typedef LocationLookup = Future<(double, double)?> Function();

/// Canlı fırsatlar, web sitesiyle aynı uçlar:
/// - `firsatlar?kategori=&siralama=&enlem=&boylam=&sayfa=&boyut=` (konum yalnız mesafe için gönderilir, saklanmaz),
/// - `firsatlar/kategoriler`, `firsatlar/{id}` (uygunluk ve aktif kod oturum açıkken gelir),
/// - `firsatlar/{id}/talep` (`Idempotency-Key`), `firsatlarim`.
///
/// - `firsatlar/okut` (kasada QR, karar 0010; `buanKazanim` kazanımı `buan/kutlamalar`'da kutlanır).
///
/// Sunucuda fırsat favorisi yok: favoriler cihazda tutulur.
class LiveOpportunityService extends OpportunityService {
  LiveOpportunityService(super.live, {required CacheStore cache, LocationLookup? location, LocationLookup? askLocation})
    : _live = live,
      _cache = cache,
      _location = location ?? _noLocation,
      _askLocation = askLocation ?? location ?? _noLocation;

  final DioClient _live;
  final CacheStore _cache;

  /// İzin önceden verilmişse konum (izin sormaz): kartlarda ve şubede mesafe için.
  final LocationLookup _location;

  /// "Yakınımda" seçilince: gerekirse izin ister.
  final LocationLookup _askLocation;

  static Future<(double, double)?> _noLocation() async => null;

  static const favoritesKey = 'opportunities.favorites';

  /// Favori süzgeci tek istekte en çok bu kadar fırsata bakar (sunucunun sayfa üst sınırı).
  static const favoritesPageSize = 100;

  /// Talep sonucundaki bilete marka / başlık / logo için açılan detayların özeti.
  final _seen = <String, Opportunity>{};

  Set<String> get _favorites => _cache.readList(favoritesKey).toSet();

  static String _sort(OpportunityFilter? f) => switch (f) {
    OpportunityFilter.newest => 'YENI',
    OpportunityFilter.ending => 'BITIS',
    OpportunityFilter.nearby => 'YAKIN',
    OpportunityFilter.favorites || null => 'ONERILEN',
  };

  static Map<String, dynamic> _at((double, double)? p) => p == null ? const {} : {'enlem': p.$1, 'boylam': p.$2};

  @override
  Future<ApiResult<List<Opportunity>>> list({String? category, OpportunityFilter? filter, int page = 1, int pageSize = 20}) async {
    final favorites = _favorites;
    final onlyFavorites = filter == OpportunityFilter.favorites;
    // "Yakınımda" konumsuz olmaz (sunucu `firsat.konum_gerekli` döner); diğer sıralamalarda konum varsa mesafe yazılır.
    final here = filter == OpportunityFilter.nearby ? await _askLocation() : await _location();
    final base = <String, dynamic>{
      'kategori': ?category,
      'siralama': _sort(filter),
      'sayfa': onlyFavorites ? 1 : page,
      'boyut': onlyFavorites ? favoritesPageSize : pageSize,
    };
    final r = await _live.get(
      LiveEndpoints.opportunities,
      query: {...base, ..._at(here)},
      parse: (d) => Json.list(d, (j) => OpportunityMappers.summary(j, favorites: favorites)),
      // Yalnız ilk sayfa çevrimdışı için saklanır; konum anahtara girmez.
      cacheKey: page == 1 ? 'opportunities' : null,
      cacheQuery: base,
    );
    // Favoriler istemcide süzülür (liste görünümü `isFavorite`a bakar): tek sayfa, sonraki sayfa yok.
    if (r case Success(:final data, :final fromCache) when onlyFavorites) return Success(data, fromCache: fromCache);
    return r;
  }

  @override
  Future<ApiResult<List<OpportunityCategory>>> categories() =>
      _live.get(LiveEndpoints.opportunityCategories, parse: OpportunityMappers.categories, cacheKey: 'opportunities.categories');

  @override
  Future<ApiResult<OpportunityDetail>> detail(String id) async {
    final favorites = _favorites;
    final r = await _live.get(
      LiveEndpoints.opportunity(id),
      query: _at(await _location()),
      parse: (d) => OpportunityMappers.detail(Json.map(d), favorites: favorites),
      cacheKey: 'opportunity.$id',
      cacheQuery: const {},
    );
    if (r case Success(:final data)) _seen[id] = data.summary;
    return r;
  }

  @override
  Future<ApiResult<void>> setFavorite(String id, {required bool value}) async {
    final next = _favorites..remove(id);
    if (value) next.add(id);
    await _cache.writeList(favoritesKey, next.toList());
    return const Success(null);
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
