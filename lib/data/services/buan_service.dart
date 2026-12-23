import 'package:flutter/foundation.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/buan/buan_badge.dart';
import '../models/buan/buan_league.dart';
import '../models/buan/buan_reward.dart';
import '../models/buan/buan_task.dart';
import '../models/buan/buan_transaction.dart';
import '../models/buan/buan_wallet.dart';
import '../models/buan/point_movement.dart';
import 'live/mappers/gift_mappers.dart';

/// Uzak veri kaynağı: BUAN cüzdan, görev listesi, pazar, lig, rozet, geçmiş.
class BuanService {
  BuanService(this._client);

  final DioClient _client;

  Future<ApiResult<BuanWallet>> wallet() =>
      _client.get(ApiEndpoints.buanWallet, parse: (d) => BuanWallet.fromJson(Json.map(d)), cacheKey: 'buan.wallet');

  /// BU'AN özeti (bakiye kutusu): harcanabilir, rezerve, toplam kazanılan, harcanan, onay bekleyen, cüzdan durumu.
  Future<ApiResult<BuanSummary>> summary() =>
      _client.get(ApiEndpoints.buanSummary, parse: (d) => BuanSummary.fromJson(Json.map(d)));

  Future<ApiResult<BuanLevel>> level() =>
      _client.get(ApiEndpoints.buanLevel, parse: (d) => BuanLevel.fromJson(Json.map(d)), cacheKey: 'buan.level');

  Future<ApiResult<BuanStreak>> streak() =>
      _client.get(ApiEndpoints.streak, parse: (d) => BuanStreak.fromJson(Json.map(d)), cacheKey: 'buan.streak');

  Future<ApiResult<List<BuanTaskGroup>>> tasks() =>
      _client.get(ApiEndpoints.buanTasks, parse: (d) => Json.list(Json.map(d)['groups'], BuanTaskGroup.fromJson), cacheKey: 'buan.tasks');

  /// Genel görev beyanı / başvurusu (Takip Et, Gönül Dostu). Sonuç panel onayına bağlıdır. Anahtar görev + yerel gün:
  /// aynı gün yeniden deneme çift kayıt açmaz, tekrarlanan görev ertesi gün yeniden tamamlanabilir (sabit anahtarda
  /// sunucu ilk günün yanıtını tekrar ederdi).
  Future<ApiResult<TaskCompleteResult>> completeTask(String id, {required bool declared, String? text}) {
    final n = DateTime.now();
    final day = '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
    return _client.post(
      ApiEndpoints.completeTask(id),
      body: {'declared': declared, 'text': ?text},
      headers: {'Idempotency-Key': 'task-$id-$day'},
      parse: (d) => TaskCompleteResult.fromJson(Json.map(d)),
    );
  }

  Future<ApiResult<BuanTransactionPage>> transactions({required BuanTxFilter filter, String? cursor}) => _client.get(
    ApiEndpoints.buanTransactions,
    query: {'type': filter.name, 'cursor': ?cursor},
    parse: (d) => BuanTransactionPage.fromJson(Json.map(d)),
    cacheKey: cursor == null ? 'buan.transactions' : null,
  );

  /// Puanlarım: bu sistemde kazanılan puanlar (görev + program tamamlama) ve toplamlar.
  Future<ApiResult<PointsPage>> points({int page = 1}) => _client.get(
    ApiEndpoints.buanPoints,
    query: {'page': page},
    parse: (d) => PointsPage.fromJson(Json.map(d)),
    cacheKey: page == 1 ? 'buan.points' : null,
  );

  Future<ApiResult<BuanMarket>> market() =>
      _client.get(ApiEndpoints.buanRewards, parse: (d) => BuanMarket.fromJson(Json.map(d)), cacheKey: 'buan.market');

  Future<ApiResult<BuanReward>> reward(String id) =>
      _client.get(ApiEndpoints.rewardDetail(id), parse: (d) => BuanReward.fromJson(Json.map(d)), cacheKey: 'buan.reward.$id');

  /// Takas. Aynı [idempotencyKey] ile tekrar deneme sunucuda çift düşüm yapmaz. [address] yalnız kargo teslimde.
  /// [childId]: puan velinin bağlı çocuğunun cüzdanından düşer ("Kimin puanıyla?"; null: kendi puanı).
  ///
  /// Mock: çocuk cüzdanıyla `buan.rewards._.redeem-child.post.json` (çocuğun kalan bakiyesi); [mockChildOutcome]
  /// verilirse `buan.rewards._.redeem-child-<sonuç>.post.json` hata zarfını okur (sözleşmedeki `hediye.*` kodları).
  Future<ApiResult<BuanRedeemResult>> redeem(String id, {required String idempotencyKey, GiftAddress? address, String? childId}) =>
      _client.post(
        childId == null
            ? ApiEndpoints.redeemReward(id)
            : '${ApiEndpoints.redeemReward(id)}-child${mockChildOutcome == null ? '' : '-$mockChildOutcome'}',
        body: {'cuzdanSahibiCocukId': ?childId},
        headers: {'Idempotency-Key': idempotencyKey},
        parse: (d) => BuanRedeemResult.fromJson(Json.map(d)),
      );

  /// Mock çocuk cüzdanı alımının hata yolu (`not-found`, `no-central`, `no-permission`, `closed`, `not-selectable`,
  /// `insufficient`, `key-conflict`); null: başarı. Yalnız mock ve testler içindir.
  @visibleForTesting
  static String? mockChildOutcome;

  /// "Kimin puanıyla?" (`hediye-cuzdanlarim`, yalnız yetişkin): kendi bakiyesi ve bağlı çocukların cüzdanları.
  /// Mock fixture'ı canlı sözleşme biçimindedir (`buan.gift-wallets.json`): biri seçilebilir, biri merkeze bağlı değil.
  Future<ApiResult<GiftWallets>> giftWallets() =>
      _client.get(ApiEndpoints.giftWallets, parse: (d) => GiftMappers.wallets(Json.map(d)));

  /// Pazar açık mı (mock'ta her zaman).
  Future<bool> giftMarketEnabled() async => true;

  /// Hediyede harcanabilir bakiye (mock: cüzdan bakiyesi).
  Future<ApiResult<int>> giftBalance() async => (await wallet()).map((w) => w.balance);

  /// Hediyelerim: alınan hediyeler, yeniden eskiye.
  Future<ApiResult<MyGiftsPage>> myGifts({int page = 1}) => _client.get(
    ApiEndpoints.myGifts,
    query: {'page': page},
    parse: (d) => MyGiftsPage.fromJson(Json.map(d)),
  );

  /// [tier]: başka kademenin salt okunur sıralaması.
  Future<ApiResult<BuanLeague>> leaderboard({required BuanLeagueScope scope, String? districtId, int? tier}) => _client.get(
    tier == null ? ApiEndpoints.leaderboard : ApiEndpoints.leaderboardTier(tier),
    query: {'scope': scope.name, 'district': ?districtId},
    parse: (d) => BuanLeague.fromJson(Json.map(d)),
    cacheKey: tier == null ? 'buan.league' : 'buan.league.$tier',
  );

  Future<ApiResult<List<BuanBadge>>> badges() =>
      _client.get(ApiEndpoints.badges, parse: (d) => Json.list(d, BuanBadge.fromJson), cacheKey: 'buan.badges');

  /// Lige katılım (açık rıza + ilçe) ya da ilçe değişikliği. Mock'ta katılım akışı yok (hep katılıyor).
  Future<ApiResult<BuanLeague>> joinLeague({required String districtId}) async => const Failure(UnavailableException());

  /// Ligden ayrılma (rıza geri alınır).
  Future<ApiResult<BuanLeague>> leaveLeague() async => const Failure(UnavailableException());

  /// Velinin çocukları ve lig durumları. Mock'ta çocuk ligi yok (bölüm gizli).
  Future<ApiResult<List<BuanChildLeague>>> childLeagues() async => const Success(<BuanChildLeague>[]);

  /// Çocuğu veli onayıyla lige al ya da ilçesini değiştir.
  Future<ApiResult<BuanChildLeague>> joinChildLeague(String childId, {required String districtId}) async =>
      const Failure(UnavailableException());

  /// Çocuğu ligden çıkar.
  Future<ApiResult<BuanChildLeague>> leaveChildLeague(String childId) async => const Failure(UnavailableException());

  /// Bursa Hesabı puan hareketleri. Mock: cüzdan geçmişinden türetilir (yalnız ilk sayfa).
  Future<ApiResult<PointMovementPage>> pointMovements({int page = 1}) async =>
      (await transactions(filter: BuanTxFilter.all)).map(
        (p) => PointMovementPage(
          items: [
            for (final t in p.items)
              PointMovement(
                id: t.id,
                type: t.amount < 0 ? PointMovementType.spend : PointMovementType.earn,
                amount: t.amount,
                title: t.title,
                at: t.createdAt,
              ),
          ],
        ),
      );
}
