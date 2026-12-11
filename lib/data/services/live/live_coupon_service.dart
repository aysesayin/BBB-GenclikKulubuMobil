import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/coupon.dart';
import '../coupon_service.dart';
import 'mappers/coupon_mappers.dart';

/// Canlı cüzdan: `bakiyem` + `kuponlarim` → [CouponWallet]; `bakiye/hareketler` (sayfalı); `kupon/ekle`.
class LiveCouponService extends CouponService {
  LiveCouponService(super.live) : _live = live;

  final DioClient _live;

  /// Hareket listesi tek sayfa (en çok 100). TODO(varsayım): mobilde sayfalama yok; ilk 50 hareket yeter.
  static const movementsPageSize = 50;

  /// İki uç birbirini beklemez: aynı anda istenir, ikisi de gelince birleşir.
  @override
  Future<ApiResult<CouponWallet>> wallet() async {
    final (balance, coupons) = await (
      _live.get(LiveEndpoints.balance, parse: Json.map, cacheKey: 'coupons.balance'),
      _live.get(LiveEndpoints.coupons, parse: _rows, cacheKey: 'coupons.items'),
    ).wait;
    if (balance case Failure(:final error)) return Failure(error);
    if (coupons case Failure(:final error)) return Failure(error);
    return Success(
      CouponMappers.wallet(balance.dataOrNull!, coupons.dataOrNull!),
      fromCache: (balance as Success).fromCache || (coupons as Success).fromCache,
    );
  }

  @override
  CouponWallet? cachedWallet() {
    final balance = _live.cached('coupons.balance', parse: Json.map);
    final coupons = _live.cached('coupons.items', parse: _rows);
    return balance == null || coupons == null ? null : CouponMappers.wallet(balance, coupons);
  }

  @override
  Future<ApiResult<List<CouponMovement>>> movements() => _live.get(
    LiveEndpoints.balanceMovements,
    query: {'sayfa': 1, 'boyut': movementsPageSize},
    parse: (d) => Json.list(d, CouponMappers.movement),
    cacheKey: 'coupons.movements',
  );

  /// `POST kupon/ekle {kod}` → `{basarili, kuponId, mesaj}`; 400 `kupon.gecersiz` → [ValidationException].
  /// Eklenen kuponun ayrıntısı `kuponlarim` listesinden okunur.
  @override
  Future<ApiResult<Coupon>> redeem(String code) async {
    final r = await _live.post(LiveEndpoints.couponAdd, body: {'kod': code}, parse: Json.map);
    if (r case Failure(:final error)) return Failure(error);
    final j = r.dataOrNull!;
    final id = j['kuponId'] as String?;
    if (j['basarili'] != true || id == null) {
      return Failure(ValidationException(serverMessage: j['mesaj'] as String?, code: 'kupon.gecersiz'));
    }
    final list = await _live.get(LiveEndpoints.coupons, parse: _rows);
    final row = list.dataOrNull?.where((c) => c['id'] == id).firstOrNull;
    return Success(row == null ? Coupon(id: id, title: (j['mesaj'] as String?) ?? code, code: code) : CouponMappers.coupon(row));
  }

  static List<Map<String, dynamic>> _rows(Object? d) => Json.list(d, (j) => j);
}
