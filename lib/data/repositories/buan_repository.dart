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
import '../services/buan_service.dart';

/// BUAN çekirdeği: cüzdan, seviye, seri, görevler, pazar, lig, rozetler, geçmiş.
///
/// [balance] tüm BUAN ekranlarının paylaştığı son bilinen bakiyedir; cüzdan
/// okunduğunda ve takas başarılı olduğunda güncellenir (ana ekran eski → yeni sayar).
abstract interface class BuanRepository {
  ValueListenable<int?> get balance;

  Future<ApiResult<BuanWallet>> wallet();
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
  Future<ApiResult<BuanRedeemResult>> redeem(BuanReward reward, {required String idempotencyKey, GiftAddress? address});

  /// Hediye pazarı açık mı (canlı `hediye-pazari`).
  Future<bool> giftMarketEnabled();

  /// Hediyede harcanabilir bakiyeyi [balance]'a yükler (canlı `hediye-bakiyem`, mock cüzdan).
  Future<ApiResult<int>> loadGiftBalance();

  Future<ApiResult<MyGiftsPage>> myGifts({int page = 1});
  Future<ApiResult<BuanLeague>> leaderboard({BuanLeagueScope scope = BuanLeagueScope.global, String? districtId});
  Future<ApiResult<List<BuanBadge>>> badges();
}

class BuanRepositoryImpl implements BuanRepository {
  BuanRepositoryImpl(this._service);

  final BuanService _service;
  final ValueNotifier<int?> _balance = ValueNotifier<int?>(null);

  @override
  ValueListenable<int?> get balance => _balance;

  @override
  Future<ApiResult<BuanWallet>> wallet() async {
    final r = await _service.wallet();
    if (r case Success(:final data)) _balance.value = data.balance;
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
  Future<ApiResult<BuanRedeemResult>> redeem(BuanReward reward, {required String idempotencyKey, GiftAddress? address}) async {
    final before = _balance.value;
    final r = _watchClosed(await _service.redeem(reward.id, idempotencyKey: idempotencyKey, address: address));
    if (r case Success(:final data)) {
      final next = data.balance ?? (before == null ? null : before - reward.price);
      if (next != null) _balance.value = next;
    }
    return r;
  }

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
    final r = _watchClosed(await _service.giftBalance());
    if (r case Success(:final data)) _balance.value = data;
    return r;
  }

  @override
  Future<ApiResult<MyGiftsPage>> myGifts({int page = 1}) async => _watchClosed(await _service.myGifts(page: page));

  @override
  Future<ApiResult<BuanLeague>> leaderboard({BuanLeagueScope scope = BuanLeagueScope.global, String? districtId}) =>
      _service.leaderboard(scope: scope, districtId: districtId);

  @override
  Future<ApiResult<List<BuanBadge>>> badges() => _service.badges();
}
