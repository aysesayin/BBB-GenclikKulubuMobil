import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/buan/buan_reward.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../data/models/opportunities/claim.dart';
import '../../../data/models/profile/coupon.dart';
import '../../../data/models/profile/discount.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../../data/repositories/coupon_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../data/repositories/profile_repository.dart';

/// Kartım › "Kartımla neler var": kartla kullanılan her şey tek yerde — fırsat cüzdanı (kullanılmadı / kullanıldı /
/// süresi doldu), BUAN bakiyesi ve hediyeler, kuponlar, indirimler. Her kaynak ayrı yüklenir; biri gelmezse diğerleri
/// yine görünür.
class CardUsageViewModel extends BaseViewModel {
  CardUsageViewModel({required this.opportunities, required this.buan, required this.coupons, required this.profile});

  final OpportunityRepository opportunities;
  final BuanRepository buan;
  final CouponRepository coupons;
  final ProfileRepository profile;

  ViewState<List<WalletItem>> deals = const ViewIdle();
  ViewState<BuanWallet> buanWallet = const ViewIdle();
  ViewState<List<MyGift>> gifts = const ViewIdle();
  ViewState<CouponWallet> couponWallet = const ViewIdle();
  ViewState<List<UserDiscount>> discounts = const ViewIdle();

  Future<void> load() async {
    deals = ViewLoading(previous: deals.dataOrNull);
    buanWallet = ViewLoading(previous: buanWallet.dataOrNull);
    gifts = ViewLoading(previous: gifts.dataOrNull);
    couponWallet = ViewLoading(previous: couponWallet.dataOrNull);
    discounts = ViewLoading(previous: discounts.dataOrNull);
    notify();
    await Future.wait([
      _fetch(opportunities.mine(), (s) => deals = s),
      _fetch(buan.wallet(), (s) => buanWallet = s),
      _fetch(buan.myGifts().then((r) => r.map((page) => page.items)), (s) => gifts = s),
      _fetch(coupons.wallet(), (s) => couponWallet = s),
      _fetch(profile.discounts(), (s) => discounts = s),
    ]);
  }

  Future<void> refresh() => load();

  Future<void> _fetch<T>(Future<ApiResult<T>> call, void Function(ViewState<T>) set) async {
    ApiResult<T> r;
    try {
      r = await call;
    } on Object {
      return;
    }
    if (isDisposed) return;
    set(switch (r) {
      Success(:final data, :final fromCache) => ViewSuccess(data, fromCache: fromCache),
      Failure(:final error, :final cached) => ViewError(error, cached: cached),
    });
    notify();
  }
}
