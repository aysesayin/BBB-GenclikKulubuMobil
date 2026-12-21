import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/child_profile_codes.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/buan/buan_reward.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../data/models/opportunities/claim.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/models/profile/coupon.dart';
import '../../../data/models/profile/discount.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../../data/repositories/coupon_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../buan/points/buan_points_store.dart';
import '../../child_profile/child_access_policy.dart';

/// Kartım › "Kartımla neler var": kartla kullanılan her şey tek yerde — fırsat cüzdanı (kullanılmadı / kullanıldı /
/// süresi doldu), BUAN bakiyesi ve hediyeler, kuponlar, indirimler. Her kaynak ayrı yüklenir; biri gelmezse diğerleri
/// yine görünür. Cihazda saklı son yanıtı olan kaynak ağı beklemeden çizilir, yanıt gelince tazelenir.
class CardUsageViewModel extends BaseViewModel {
  /// [points] verilirse BU'AN hücresi her sayfanın gösterdiği sayıyı ve yolda puanı okur (canlıda cüzdan ucu yok;
  /// verilmezse hücre `buan.wallet()`'tan dolar, canlıda gizlenir).
  ///
  /// Çocuk oturumunda ([childAccess]) veliye ait (kupon, indirim) ve izni kapalı (FIRSAT, BUAN, HEDIYE) kaynaklar hiç
  /// istenmez; satırları zaten çizilmez ([ChildAccessPolicy]), bölüm sunucunun vereceği 403 ile kapanır.
  CardUsageViewModel({
    required this.opportunities,
    required this.buan,
    required this.coupons,
    required this.profile,
    this.points,
    ChildAccess Function()? childAccess,
  }) : _childAccess = childAccess ?? (() => ChildAccess.adult) {
    points?.addListener(_onPoints);
  }

  final ChildAccess Function() _childAccess;

  final OpportunityRepository opportunities;
  final BuanRepository buan;
  final BuanPointsStore? points;
  final CouponRepository coupons;
  final ProfileRepository profile;

  ViewState<List<WalletItem>> deals = const ViewIdle();
  ViewState<BuanWallet> buanWallet = const ViewIdle();
  ViewState<List<MyGift>> gifts = const ViewIdle();
  ViewState<CouponWallet> couponWallet = const ViewIdle();
  ViewState<List<UserDiscount>> discounts = const ViewIdle();

  Future<void> load() async {
    // Eldeki içerik, yoksa cihazda saklı son yanıt: yükleme sürerken iskelet yerine bu görünür.
    deals = ViewLoading(previous: deals.dataOrPrevious ?? _saved(opportunities.cachedMine));
    buanWallet = ViewLoading(previous: buanWallet.dataOrPrevious);
    gifts = ViewLoading(previous: gifts.dataOrPrevious);
    couponWallet = ViewLoading(previous: couponWallet.dataOrPrevious ?? _saved(coupons.cachedWallet));
    discounts = ViewLoading(previous: discounts.dataOrPrevious ?? _saved(profile.cachedDiscounts));
    notify();
    final access = _childAccess();
    await Future.wait([
      _fetch(_gate(access, Routes.myOpportunities, opportunities.mine), (s) => deals = s),
      _fetch(_gate(access, Routes.points, _buanPoints), (s) => buanWallet = s),
      _fetch(_gate(access, Routes.myGifts, () => buan.myGifts().then((r) => r.map((page) => page.items))), (s) => gifts = s),
      _fetch(_gate(access, Routes.coupons, coupons.wallet), (s) => couponWallet = s),
      _fetch(_gate(access, Routes.discounts, profile.discounts), (s) => discounts = s),
    ]);
  }

  /// Çocukta [route] kapalıysa istek gitmez, sunucunun vereceği 403 döner.
  static Future<ApiResult<T>> _gate<T>(ChildAccess access, String route, Future<ApiResult<T>> Function() call) async =>
      switch (ChildAccessPolicy.blockOf(access, route)) {
        null => call(),
        ChildParentOnly() => Failure<T>(const ForbiddenException(code: ChildProfileCodes.parentRequired)),
        ChildPermissionOff(:final permission) => Failure<T>(
          ForbiddenException(code: ChildProfileCodes.permissionOff, extras: {ChildProfileCodes.permissionExtra: permission.wire}),
        ),
      };

  Future<void> refresh() => load();

  /// Ortak puan: okunabildiyse gösterilen sayı + yolda puan; okunamadıysa cüzdan sonucu (canlıda "yok" → hücre gizli).
  Future<ApiResult<BuanWallet>> _buanPoints() async {
    final store = points;
    if (store == null) return buan.wallet();
    final r = await store.refresh();
    return switch (_storeWallet(store)) {
      final BuanWallet w => Success(w),
      null => r.wallet,
    };
  }

  static BuanWallet? _storeWallet(BuanPointsStore s) => switch (s.balance) {
    final int b => BuanWallet(balance: b, pending: s.pending),
    null => null,
  };

  /// Puan başka sayfada ya da kendiliğinden tazelenince hücre de aynı sayıya geçer.
  void _onPoints() {
    final w = _storeWallet(points!);
    if (isDisposed || w == null || buanWallet.isLoading || w == buanWallet.dataOrNull) return;
    buanWallet = ViewSuccess(w);
    notify();
  }

  @override
  void dispose() {
    points?.removeListener(_onPoints);
    super.dispose();
  }

  /// Saklı yanıt okunamazsa (bozuk kayıt) ağ yanıtı beklenir.
  static T? _saved<T>(T? Function() read) {
    try {
      return read();
    } on Object {
      return null;
    }
  }

  Future<void> _fetch<T>(Future<ApiResult<T>> call, void Function(ViewState<T>) set) async {
    ApiResult<T> r;
    try {
      r = await call;
    } on Object catch (e) {
      // Beklenmeyen hata iskeleti sonsuza dek döndürmesin: bölüm "Tekrar dene" der.
      r = Failure(ParseException(e));
    }
    if (isDisposed) return;
    set(switch (r) {
      Success(:final data, :final fromCache) => ViewSuccess(data, fromCache: fromCache),
      Failure(:final error, :final cached) => ViewError(error, cached: cached),
    });
    notify();
  }
}
