import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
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
/// yine görünür. Cihazda saklı son yanıtı olan kaynak ağı beklemeden çizilir, yanıt gelince tazelenir.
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
    // Eldeki içerik, yoksa cihazda saklı son yanıt: yükleme sürerken iskelet yerine bu görünür.
    deals = ViewLoading(previous: deals.dataOrPrevious ?? _saved(opportunities.cachedMine));
    buanWallet = ViewLoading(previous: buanWallet.dataOrPrevious);
    gifts = ViewLoading(previous: gifts.dataOrPrevious);
    couponWallet = ViewLoading(previous: couponWallet.dataOrPrevious ?? _saved(coupons.cachedWallet));
    discounts = ViewLoading(previous: discounts.dataOrPrevious ?? _saved(profile.cachedDiscounts));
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
