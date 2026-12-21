import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../../core/utils/formatters.dart';
import '../models/opportunities/claim.dart';
import '../models/opportunities/counter_use.dart';
import '../models/opportunities/opportunity.dart';

/// Uzak veri kaynağı: fırsatlar (C1–C4).
class OpportunityService {
  OpportunityService(this._client);

  final DioClient _client;

  /// `GET /opportunities?cat=&filter=&q=&page=&pageSize=` — sayfalama `meta` ile. Mock sorguyu yok saydığı için arama ve
  /// popüler sırası yanıt okunurken uygulanır.
  Future<ApiResult<List<Opportunity>>> list({
    String? category,
    OpportunityFilter? filter,
    String? search,
    int page = 1,
    int pageSize = 20,
  }) => _client.get(
    ApiEndpoints.opportunities,
    query: {'page': page, 'pageSize': pageSize, 'cat': ?category, if (filter != null) 'filter': filter.query, 'q': ?search},
    parse: (d) {
      final all = Json.list(d, Opportunity.fromJson);
      final q = search == null ? null : trLower(search);
      final found = q == null ? all : [for (final o in all) if (trLower('${o.title} ${o.brand}').contains(q)) o];
      if (filter != OpportunityFilter.popular) return found;
      return [...found.where((o) => o.isPopular), ...found.where((o) => !o.isPopular)];
    },
    // Yalnız ilk sayfa çevrimdışı için saklanır (arama saklanmaz).
    cacheKey: page == 1 && search == null ? 'opportunities' : null,
  );

  Future<ApiResult<List<OpportunityCategory>>> categories() => _client.get(
    ApiEndpoints.opportunityCategories,
    parse: (d) => Json.list(d, OpportunityCategory.fromJson),
    cacheKey: 'opportunities.categories',
  );

  Future<ApiResult<OpportunityDetail>> detail(String id) =>
      _client.get(ApiEndpoints.opportunityDetail(id), parse: (d) => OpportunityDetail.fromJson(Json.map(d)), cacheKey: 'opportunity.$id');

  /// Sitedeki adresle (`/firsatlar/{slug}`) detay. Mock verisinde slug yok: kimlik gibi okunur.
  Future<ApiResult<OpportunityDetail>> detailBySlug(String slug) => detail(slug);

  // TODO(varsayım): favori ekleme/çıkarma tek uçta `{isFavorite: bool}` gövdesiyle yapılır.
  Future<ApiResult<void>> setFavorite(String id, {required bool value}) =>
      _client.post(ApiEndpoints.favoriteOpportunity(id), body: {'isFavorite': value}, parse: Json.ignore);

  Future<ApiResult<ClaimResult>> claim(String id, {required String idempotencyKey}) => _client.post(
    ApiEndpoints.claimOpportunity(id),
    headers: {'Idempotency-Key': idempotencyKey},
    parse: (d) => ClaimResult.fromJson(Json.map(d)),
  );

  /// Kasada okutma. Mock API'de uç yok: demo sonucu döner.
  Future<ApiResult<CounterUse>> redeemAtCounter(CounterCode code) async => Success(
    CounterUse(useId: 'demo', opportunityId: code.f ?? '', title: 'Fırsat', partnerName: '', usedAt: DateTime.now(), buanReward: 40),
  );

  /// Cüzdan: tüm durumlar tek çağrıda (sayaçlar için); çevrimdışı da açılsın diye önbellekli.
  Future<ApiResult<List<WalletItem>>> mine() =>
      _client.get(ApiEndpoints.myOpportunities, parse: (d) => Json.list(d, WalletItem.fromJson), cacheKey: 'opportunities.mine');

  /// [mine]'ın son saklanan yanıtı (ağa çıkmaz); yoksa null.
  List<WalletItem>? cachedMine() => _client.cached('opportunities.mine', parse: (d) => Json.list(d, WalletItem.fromJson));
}
