import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/buan/buan_badge.dart';
import '../../models/buan/buan_league.dart';
import '../../models/buan/buan_reward.dart';
import '../../models/buan/buan_task.dart';
import '../../models/buan/buan_transaction.dart';
import '../../models/buan/buan_wallet.dart';
import '../../models/buan/point_movement.dart';
import '../buan_service.dart';
import 'mappers/buan_account_mappers.dart';
import 'mappers/buan_mappers.dart';
import 'mappers/gift_mappers.dart';

/// Canlı BU'AN: görevler (`buan/gorevler`, oturumla kişi durumu dolar), tamamlama (`buan/gorevler/{kod}/tamamla`)
/// ve BU'AN geçmişi (`buan/gecmisim`, eski sunucuda `buan/gorevlerim`), özet (`buan/ozetim`), seviye (`buan/seviye`),
/// giriş serisi (`buan/seri`), rozetler (`buan/rozetler`) ve haftalık lig (`buan/lig`). Puan Bursa Hesabı cüzdanına
/// yazılır; cüzdan ucu (`wallet`) yok → [UnavailableException]: bakiye `buan/ozetim`'den, o da yoksa eski türetmeyle.
class LiveBuanService extends BuanService {
  LiveBuanService(super.live) : _live = live;

  final DioClient _live;

  static const historyPageSize = 20;

  static Future<ApiResult<T>> _none<T>() async => Failure<T>(const UnavailableException());

  @override
  Future<ApiResult<BuanWallet>> wallet() => _none();

  /// `GET buan/ozetim`: bakiye kutusunun tek kaynağı (harcanabilir, rezerve, döküm, cüzdan durumu). Önbelleğe alınmaz
  /// (bakiye anlık). Uç yoksa (404, eski sunucu) [UnavailableException]: çağıran eski türetmeye döner.
  @override
  Future<ApiResult<BuanSummary>> summary() =>
      _soonIfMissing(_live.get(LiveEndpoints.buanSummary, parse: (d) => BuanMappers.summary(Json.map(d))));

  /// `GET buan/seviye`: seviye bu sitede kazanılan puanın yerel toplamıdır (görev + seri + program tamamlama).
  @override
  Future<ApiResult<BuanLevel>> level() =>
      _soonIfMissing(_live.get(LiveEndpoints.buanLevel, parse: (d) => BuanMappers.level(Json.map(d)), cacheKey: 'buan.level'));

  /// `GET buan/seri`: web ve uygulama girişlerinin ortak serisi (site `buan/gunluk-giris`, uygulama
  /// `buan/uygulama-girisi` ile günü yazar). Uç yayında değilse (404) [UnavailableException] → seri çizilmez.
  @override
  Future<ApiResult<BuanStreak>> streak() =>
      _soonIfMissing(_live.get(LiveEndpoints.buanStreak, parse: (d) => BuanMappers.streak(Json.map(d)), cacheKey: 'buan.streak'));

  /// Uç yayında değilse (404) [UnavailableException]: bölüm çizilmez, sayfası açık durmaz ("Yakında" yok).
  static Future<ApiResult<T>> _soonIfMissing<T>(Future<ApiResult<T>> call) async => switch (await call) {
    Failure(error: NotFoundException()) => Failure<T>(const UnavailableException()),
    final r => r,
  };

  /// Mobil BU'AN açık mı (`buan/mobil-durumu` `etkin`; adım ve uygulama girişi uçları). Okunamazsa kapalı sayılır.
  static Future<bool> mobileEnabled(DioClient live) async =>
      (await live.get(LiveEndpoints.buanMobileStatus, parse: Json.map)).dataOrNull?['etkin'] == true;

  /// Yalnız uygulamada tamamlanabilen görevler ([BuanMappers.listable]): mobil BU'AN kapalıyken adım ve uygulama
  /// girişi görevleri, her durumda izlenen işi "beyan" ettiren görevler listelenmez.
  @override
  Future<ApiResult<List<BuanTaskGroup>>> tasks() async {
    final (mobile, r) = await (mobileEnabled(_live), _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.groups, cacheKey: 'buan.tasks')).wait;
    return r.map((groups) => BuanMappers.listableGroups(groups, mobile: mobile));
  }

  /// Beyan görevinde [text] (`metinGerekir` ise zorunlu) gönderilir. Dönem hakkı doldu, onay bekleyen beyan var, yaş
  /// sınırı, Bursa Hesabı bağlı değil ya da puan yazımı kapalı (`buan.puan_kapali`) → 422, sunucu mesajıyla.
  @override
  Future<ApiResult<TaskCompleteResult>> completeTask(String id, {required bool declared, String? text}) => _live.post(
    LiveEndpoints.buanTaskComplete(id),
    body: {'metin': ?text},
    parse: (d) => BuanMappers.completeResult(Json.map(d)),
  );

  /// `buan/gecmisim` yok (404, eski sunucu): geçmiş bu oturumda `buan/gorevlerim`'den okunur.
  bool _historyMissing = false;

  /// BU'AN geçmişi en yeni önce (`buan/gecmisim`: görev gönderimleri + görev dışı bonuslar); imleç sayfa numarasıdır.
  /// Eski sunucuda uç yoksa (404) yalnız görev satırları (`buan/gorevlerim`). Bu sistemde harcama yok: "Harcama"
  /// süzgeci boş döner.
  @override
  Future<ApiResult<BuanTransactionPage>> transactions({required BuanTxFilter filter, String? cursor}) async {
    if (filter == BuanTxFilter.spend) return const Success(BuanTransactionPage());
    final page = int.tryParse(cursor ?? '') ?? 1;
    final query = {'sayfa': page, 'boyut': historyPageSize};
    var r = _historyMissing
        ? null
        : await _live.get(
            LiveEndpoints.buanHistory,
            query: query,
            parse: (d) => Json.list(d, BuanMappers.historyEntry),
            cacheKey: page == 1 ? 'buan.history' : null,
          );
    if (r case Failure(error: NotFoundException())) {
      _historyMissing = true;
      r = null;
    }
    r ??= await _live.get(
      LiveEndpoints.buanMyTasks,
      query: query,
      parse: (d) => Json.list(d, BuanMappers.transaction),
      cacheKey: page == 1 ? 'buan.transactions' : null,
    );
    return switch (r) {
      Success(:final data, :final meta, :final fromCache) => Success(
        BuanTransactionPage(items: data, nextCursor: (meta?.hasMore ?? false) ? '${page + 1}' : null),
        fromCache: fromCache,
      ),
      Failure(:final error, :final cached) => Failure(error, cached: cached == null ? null : BuanTransactionPage(items: cached)),
    };
  }

  /// `GET puanlarim` (oturumlu): BU'AN ve program tamamlama puanları, en yeni önce.
  @override
  Future<ApiResult<PointsPage>> points({int page = 1}) => _live.get(
    LiveEndpoints.myPoints,
    query: {'sayfa': page, 'boyut': historyPageSize},
    parse: (d) => BuanMappers.points(Json.map(d)),
    cacheKey: page == 1 ? 'buan.points' : null,
  );

  /// Hediye pazarı (`hediyeler`): katalog ve uygunluk Bursa Hesabı'ndan; önbelleğe alınmaz (stok, bakiye kişiye göre).
  @override
  Future<ApiResult<BuanMarket>> market() => _live.get(LiveEndpoints.gifts, parse: GiftMappers.market);

  @override
  Future<ApiResult<BuanReward>> reward(String id) => _live.get(LiveEndpoints.gift(id), parse: (d) => GiftMappers.reward(Json.map(d)));

  /// `POST hediyeler/{id}/al`: aynı anahtarla tekrar aynı talebi döner. Adres cihazda saklanmaz. [childId] gövdede
  /// `cuzdanSahibiCocukId` (puan çocuktan düşer, `kalanBakiye` çocuğun cüzdanıdır); aynı anahtar başka cüzdanla gelirse
  /// 409 `hediye.idempotency_catisiyor`, bu yüzden çağıran cüzdan değişince yeni anahtar üretir.
  @override
  Future<ApiResult<BuanRedeemResult>> redeem(String id, {required String idempotencyKey, GiftAddress? address, String? childId}) =>
      _live.post(
        LiveEndpoints.giftBuy(id),
        headers: {'Idempotency-Key': idempotencyKey},
        body: {'teslimAdresi': address?.toBody(), 'cuzdanSahibiCocukId': ?childId},
        parse: (d) => GiftMappers.redeem(Json.map(d)),
      );

  /// `GET hediye-cuzdanlarim` (yalnız yetişkin; çağıran çocuk oturumunda istemez). Önbelleğe alınmaz: bakiye anlık.
  @override
  Future<ApiResult<GiftWallets>> giftWallets() =>
      _live.get(LiveEndpoints.giftWallets, parse: (d) => GiftMappers.wallets(Json.map(d)));

  /// `GET hediye-pazari` (oturumsuz); ulaşılamazsa kapalı sayılır.
  @override
  Future<bool> giftMarketEnabled() async =>
      (await _live.get(LiveEndpoints.giftMarket, parse: Json.map)).dataOrNull?['etkin'] == true;

  @override
  Future<ApiResult<int>> giftBalance() =>
      _live.get(LiveEndpoints.giftBalance, parse: (d) => (Json.map(d)['harcanabilir'] as num?)?.toInt() ?? 0);

  @override
  Future<ApiResult<MyGiftsPage>> myGifts({int page = 1}) async {
    final r = await _live.get(
      LiveEndpoints.myGifts,
      query: {'sayfa': page, 'boyut': historyPageSize},
      parse: (d) => Json.list(d, GiftMappers.gift),
    );
    return switch (r) {
      Success(:final data, :final meta) => Success(MyGiftsPage(items: data, nextPage: (meta?.hasMore ?? false) ? page + 1 : null)),
      Failure(:final error) => Failure(error),
    };
  }

  /// `GET buan/lig?kapsam=&kademe=`: İlçe kişinin kendi ilçesidir ([districtId] gönderilmez); [tier] yalnız Genel'de
  /// başka kademenin salt okunur sıralaması. Önbelleğe alınmaz: katılım ve sıralama anlık.
  @override
  Future<ApiResult<BuanLeague>> leaderboard({required BuanLeagueScope scope, String? districtId, int? tier}) => _soonIfMissing(
    _live.get(
      LiveEndpoints.buanLeague,
      query: {'kapsam': BuanMappers.leagueScopes[scope], if (scope == BuanLeagueScope.global) 'kademe': ?tier},
      parse: (d) => BuanMappers.league(Json.map(d)),
    ),
  );

  /// `POST buan/lig/katilim {onay: true, ilceKodu}`: ilk katılım ya da ilçe değişikliği (ayda bir; erken → 422
  /// `buan.ilce_degisim_siniri`). 18 yaş altı → 422 `buan.lig_veli_onayi_gerekli` / `buan.lig_uygun_degil`.
  @override
  Future<ApiResult<BuanLeague>> joinLeague({required String districtId}) => _live.post(
    LiveEndpoints.buanLeagueJoin,
    body: {'onay': true, 'ilceKodu': districtId},
    parse: (d) => BuanMappers.league(Json.map(d)),
  );

  @override
  Future<ApiResult<BuanLeague>> leaveLeague() =>
      _live.delete(LiveEndpoints.buanLeagueJoin, parse: (d) => BuanMappers.league(Json.map(d)));

  /// `GET buan/lig/cocuklar`: velinin çocukları ve lig durumları; önbelleğe alınmaz.
  @override
  Future<ApiResult<List<BuanChildLeague>>> childLeagues() =>
      _soonIfMissing(_live.get(LiveEndpoints.buanLeagueChildren, parse: (d) => Json.list(d, BuanAccountMappers.childLeague)));

  /// `POST buan/lig/cocuklar/{id}/katilim {onay: true, ilceKodu}`. Hesabı yok / yetişkin → 422 `buan.cocuk_hesabi_yok` /
  /// `buan.cocuk_yetiskin`; ilçe ayda bir → 422 `buan.ilce_degisim_siniri`.
  @override
  Future<ApiResult<BuanChildLeague>> joinChildLeague(String childId, {required String districtId}) => _live.post(
    LiveEndpoints.buanLeagueChildJoin(childId),
    body: {'onay': true, 'ilceKodu': districtId},
    parse: (d) => BuanAccountMappers.childLeague(Json.map(d)),
  );

  @override
  Future<ApiResult<BuanChildLeague>> leaveChildLeague(String childId) =>
      _live.delete(LiveEndpoints.buanLeagueChildJoin(childId), parse: (d) => BuanAccountMappers.childLeague(Json.map(d)));

  /// `GET puan-hareketlerim?sayfa=&boyut=`: Bursa Hesabı'ndaki bütün hareketler. Pazar kapalı → 503 `hediye.kapali`,
  /// hesap bağlı değil → 422 `hediye.merkez_hesabi_yok`.
  @override
  Future<ApiResult<PointMovementPage>> pointMovements({int page = 1}) async {
    final r = await _soonIfMissing(
      _live.get(
        LiveEndpoints.pointMovements,
        query: {'sayfa': page, 'boyut': historyPageSize},
        parse: (d) => Json.list(d, BuanAccountMappers.movement),
      ),
    );
    return switch (r) {
      Success(:final data, :final meta) =>
        Success(PointMovementPage(items: data, nextPage: (meta?.hasMore ?? false) ? page + 1 : null)),
      Failure(:final error) => Failure(error),
    };
  }

  /// `GET buan/rozetler`: kazanılan ve kilitli rozetler.
  @override
  Future<ApiResult<List<BuanBadge>>> badges() =>
      _soonIfMissing(_live.get(LiveEndpoints.buanBadges, parse: BuanMappers.badges, cacheKey: 'buan.badges'));
}
