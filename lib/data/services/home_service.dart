import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/home/home_feed.dart';

/// Keşfet: tüm bloklar tek çağrıda (`GET /home`). Çevrimdışı için önbelleğe yazılır.
class HomeService {
  HomeService(this._client);

  final DioClient _client;

  static const cacheKey = 'home';

  Future<ApiResult<HomeFeed>> home() => _client.get(ApiEndpoints.home, parse: (d) => HomeFeed.fromJson(Json.map(d)), cacheKey: cacheKey);

  /// Ekrandaki akışın ([shown]) yalnız BU'AN bölümleri (görev, seri, lig, puan) yenilenmiş hâli. Tek uçlu mock'ta akışın
  /// tamamı yeniden gelir.
  Future<ApiResult<HomeFeed>> refreshBuan(HomeFeed shown) => home();

  /// [home]'un döndürdüğü [feed]'e yetişmeyen ek bölümler: gelince yalnız o bölümü dolu bir akış verir
  /// ([HomeSection.copy] ile eklenir). Tek uçlu mock'ta hep boş.
  Map<HomeSection, Future<HomeFeed>> lateSections(HomeFeed feed) => const {};
}
