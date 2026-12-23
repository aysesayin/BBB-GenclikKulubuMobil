import 'package:flutter/foundation.dart';

import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/gift_market_flag.dart';
import '../models/buan/buan_badge.dart';
import '../models/buan/buan_league.dart';
import '../models/buan/buan_reward.dart';
import '../models/buan/buan_task.dart';
import '../models/buan/buan_transaction.dart';
import '../models/buan/buan_wallet.dart';
import '../models/buan/point_movement.dart';
import '../services/buan_service.dart';

/// BUAN çekirdeği: cüzdan, seviye, seri, görevler, pazar, lig, rozetler, geçmiş.
///
/// [balance] tüm BUAN ekranlarının paylaştığı son bilinen bakiyedir; cüzdan
/// okunduğunda ve takas başarılı olduğunda güncellenir (ana ekran eski → yeni sayar).
abstract interface class BuanRepository {
  ValueListenable<int?> get balance;

  Future<ApiResult<BuanWallet>> wallet();

  /// BU'AN özeti (canlı `buan/ozetim`): bakiye kutusunun tek kaynağı. Cüzdan okunduysa harcanabilir puan [balance]'a
  /// yazılır. Uç yoksa (eski sunucu) [UnavailableException]: çağıran eski türetmeye döner.
  Future<ApiResult<BuanSummary>> summary();
  Future<ApiResult<BuanLevel>> level();
  Future<ApiResult<BuanStreak>> streak();
  Future<ApiResult<List<BuanTaskGroup>>> tasks();

  /// Akışı olmayan görevler için beyan (`declared: true`) ya da başvuru.
  Future<ApiResult<TaskCompleteResult>> completeTask(String id, {bool declared = false, String? text});
  Future<ApiResult<BuanTransactionPage>> transactions({BuanTxFilter filter = BuanTxFilter.all, String? cursor});

  /// Puanlarım: görev ve program tamamlama puanları (sayfa 1'den).
  Future<ApiResult<PointsPage>> points({int page = 1});
  Future<ApiResult<BuanMarket>> market();
  Future<ApiResult<BuanReward>> reward(String id);
  /// [childId]: puan velinin bağlı çocuğunun cüzdanından düşer; paylaşılan [balance] (velinin) değişmez.
  Future<ApiResult<BuanRedeemResult>> redeem(BuanReward reward, {required String idempotencyKey, GiftAddress? address, String? childId});

  /// "Kimin puanıyla?" cüzdanları (canlı `hediye-cuzdanlarim`, yalnız yetişkin).
  Future<ApiResult<GiftWallets>> giftWallets();

  /// Hediye pazarı açık mı (canlı `hediye-pazari`).
  Future<bool> giftMarketEnabled();

  /// Hediyede harcanabilir bakiyeyi [balance]'a yükler (canlı `hediye-bakiyem`, mock cüzdan).
  Future<ApiResult<int>> loadGiftBalance();

  Future<ApiResult<MyGiftsPage>> myGifts({int page = 1});
  Future<ApiResult<BuanLeague>> leaderboard({BuanLeagueScope scope = BuanLeagueScope.global, String? districtId, int? tier});
  Future<ApiResult<List<BuanBadge>>> badges();

  /// Lige katıl (açık rıza + ilçe) ya da katılıyorsa ilçeyi değiştir; yanıt Genel lig görünümüdür.
  Future<ApiResult<BuanLeague>> joinLeague({required String districtId});

  /// Ligden ayrıl: sıralamalardan hemen çıkar.
  Future<ApiResult<BuanLeague>> leaveLeague();

  /// Velinin çocukları ve lig durumları (canlı `buan/lig/cocuklar`).
  Future<ApiResult<List<BuanChildLeague>>> childLeagues();

  /// Çocuğu veli onayıyla lige al (ilçe zorunlu); yanıt çocuğun yeni durumu.
  Future<ApiResult<BuanChildLeague>> joinChildLeague(String childId, {required String districtId});

  /// Çocuğu ligden çıkar.
  Future<ApiResult<BuanChildLeague>> leaveChildLeague(String childId);

  /// Bursa Hesabı puan hareketleri (canlı `puan-hareketlerim`), yeniden eskiye.
  Future<ApiResult<PointMovementPage>> pointMovements({int page = 1});
}

class BuanRepositoryImpl implements BuanRepository {
  /// [session] oturum değişince bildirir, [userId] oturumdaki kullanıcıyı verir: kullanıcı değişince (çıkış, başka
  /// hesapla giriş) paylaşılan [balance] silinir; yoksa misafir ya da sonraki kullanıcı öncekinin bakiyesini görürdü.
  BuanRepositoryImpl(this._service, {Listenable? session, String? Function()? userId}) : _userId = userId ?? _noUser {
    _owner = _userId();
    session?.addListener(_onSession);
  }

  final BuanService _service;
  final String? Function() _userId;
  final ValueNotifier<int?> _balance = ValueNotifier<int?>(null);

  /// Bakiyenin ait olduğu kullanıcı.
  String? _owner;

  static String? _noUser() => null;

  void _onSession() {
    final id = _userId();
    if (id == _owner) return;
    _owner = id;
    _balance.value = null;
  }

  /// Yanıt gelene kadar kullanıcı değiştiyse (çıkış) bakiye yazılmaz.
  void _setBalance(int value, String? owner) {
    if (owner == _owner) _balance.value = value;
  }

  @override
  ValueListenable<int?> get balance => _balance;

  @override
  Future<ApiResult<BuanWallet>> wallet() async {
    final owner = _owner;
    final r = await _service.wallet();
    if (r case Success(:final data)) _setBalance(data.balance, owner);
    return r;
  }

  @override
  Future<ApiResult<BuanSummary>> summary() async {
    final owner = _owner;
    final r = await _service.summary();
    if (r case Success(data: BuanSummary(hasSpendable: true, :final spendable?))) _setBalance(spendable, owner);
    return r;
  }

  @override
  Future<ApiResult<BuanLevel>> level() => _service.level();

  @override
  Future<ApiResult<BuanStreak>> streak() => _service.streak();

  @override
  Future<ApiResult<List<BuanTaskGroup>>> tasks() => _service.tasks();

  @override
  Future<ApiResult<TaskCompleteResult>> completeTask(String id, {bool declared = false, String? text}) =>
      _service.completeTask(id, declared: declared, text: text);

  @override
  Future<ApiResult<BuanTransactionPage>> transactions({BuanTxFilter filter = BuanTxFilter.all, String? cursor}) =>
      _service.transactions(filter: filter, cursor: cursor);

  @override
  Future<ApiResult<PointsPage>> points({int page = 1}) => _service.points(page: page);

  @override
  Future<ApiResult<BuanMarket>> market() => _service.market();

  @override
  Future<ApiResult<BuanReward>> reward(String id) => _service.reward(id);

  @override
  Future<ApiResult<BuanRedeemResult>> redeem(
    BuanReward reward, {
    required String idempotencyKey,
    GiftAddress? address,
    String? childId,
  }) async {
    final before = _balance.value;
    final owner = _owner;
    final r = _watchClosed(await _service.redeem(reward.id, idempotencyKey: idempotencyKey, address: address, childId: childId));
    // Çocuğun cüzdanıyla alımda `kalanBakiye` çocuğundur: velinin bakiyesine yazılmaz.
    if (childId != null) return r;
    if (r case Success(:final data)) {
      final next = data.balance ?? (before == null ? null : before - reward.price);
      if (next != null) _setBalance(next, owner);
    }
    return r;
  }

  @override
  Future<ApiResult<GiftWallets>> giftWallets() async => _watchClosed(await _service.giftWallets());

  /// 503 `hediye.kapali` → pazar kapandı; giriş ve rotalar gizlenir.
  static ApiResult<T> _watchClosed<T>(ApiResult<T> r) {
    if (r case Failure(error: MaintenanceException(code: 'hediye.kapali'))) GiftMarketFlag.enabled.value = false;
    return r;
  }

  @override
  Future<bool> giftMarketEnabled() async {
    final on = await _service.giftMarketEnabled();
    GiftMarketFlag.enabled.value = on;
    return on;
  }

  @override
  Future<ApiResult<int>> loadGiftBalance() async {
    final owner = _owner;
    final r = _watchClosed(await _service.giftBalance());
    if (r case Success(:final data)) _setBalance(data, owner);
    return r;
  }

  @override
  Future<ApiResult<MyGiftsPage>> myGifts({int page = 1}) async => _watchClosed(await _service.myGifts(page: page));

  @override
  Future<ApiResult<BuanLeague>> leaderboard({BuanLeagueScope scope = BuanLeagueScope.global, String? districtId, int? tier}) =>
      _service.leaderboard(scope: scope, districtId: districtId, tier: tier);

  @override
  Future<ApiResult<List<BuanBadge>>> badges() => _service.badges();

  @override
  Future<ApiResult<BuanLeague>> joinLeague({required String districtId}) => _service.joinLeague(districtId: districtId);

  @override
  Future<ApiResult<BuanLeague>> leaveLeague() => _service.leaveLeague();

  @override
  Future<ApiResult<List<BuanChildLeague>>> childLeagues() => _service.childLeagues();

  @override
  Future<ApiResult<BuanChildLeague>> joinChildLeague(String childId, {required String districtId}) =>
      _service.joinChildLeague(childId, districtId: districtId);

  @override
  Future<ApiResult<BuanChildLeague>> leaveChildLeague(String childId) => _service.leaveChildLeague(childId);

  @override
  Future<ApiResult<PointMovementPage>> pointMovements({int page = 1}) async =>
      _watchClosed(await _service.pointMovements(page: page));
}
