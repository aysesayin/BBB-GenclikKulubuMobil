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
import '../buan_service.dart';
import 'mappers/buan_mappers.dart';

/// Canlı BU'AN: görevler (`buan/gorevler`, oturumla kişi durumu dolar), tamamlama (`buan/gorevler/{kod}/tamamla`)
/// ve görev geçmişi (`buan/gorevlerim`). Puan Bursa Hesabı cüzdanına yazılır; bakiye, seviye, seri, pazar, lig ve
/// rozet bu API'de yok → [UnavailableException] (ekranlar bu bölümleri çizmez).
class LiveBuanService extends BuanService {
  LiveBuanService(super.live) : _live = live;

  final DioClient _live;

  static const historyPageSize = 20;

  static Future<ApiResult<T>> _none<T>() async => Failure<T>(const UnavailableException());

  @override
  Future<ApiResult<BuanWallet>> wallet() => _none();

  @override
  Future<ApiResult<BuanLevel>> level() => _none();

  @override
  Future<ApiResult<BuanStreak>> streak() => _none();

  @override
  Future<ApiResult<List<BuanTaskGroup>>> tasks() => _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.groups, cacheKey: 'buan.tasks');

  /// Beyan görevinde [text] (`metinGerekir` ise zorunlu) gönderilir. Dönem hakkı doldu, onay bekleyen beyan var, yaş
  /// sınırı, Bursa Hesabı bağlı değil ya da puan yazımı kapalı (`buan.puan_kapali`) → 422, sunucu mesajıyla.
  @override
  Future<ApiResult<TaskCompleteResult>> completeTask(String id, {required bool declared, String? text}) => _live.post(
    LiveEndpoints.buanTaskComplete(id),
    body: {'metin': ?text},
    parse: (d) => BuanMappers.completeResult(Json.map(d)),
  );

  /// Görev geçmişi en yeni önce; imleç sayfa numarasıdır. Bu sistemde harcama yok: "Harcama" süzgeci boş döner.
  @override
  Future<ApiResult<BuanTransactionPage>> transactions({required BuanTxFilter filter, String? cursor}) async {
    if (filter == BuanTxFilter.spend) return const Success(BuanTransactionPage());
    final page = int.tryParse(cursor ?? '') ?? 1;
    final r = await _live.get(
      LiveEndpoints.buanMyTasks,
      query: {'sayfa': page, 'boyut': historyPageSize},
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

  @override
  Future<ApiResult<BuanMarket>> market() => _none();

  @override
  Future<ApiResult<BuanReward>> reward(String id) => _none();

  @override
  Future<ApiResult<BuanRedeemResult>> redeem(String id, {required String idempotencyKey}) => _none();

  @override
  Future<ApiResult<BuanLeague>> leaderboard({required BuanLeagueScope scope, String? districtId}) => _none();

  @override
  Future<ApiResult<List<BuanBadge>>> badges() => _none();
}
