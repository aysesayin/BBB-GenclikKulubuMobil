import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/coupon.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/view_model/card_usage_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'card_mocks.dart';

/// Kartım › "Kartımla neler var": saklı yanıt ağı beklemeden görünür, ağ yanıtı onu tazeler.
void main() {
  late MockUsageOpportunityRepository opportunities;
  late MockUsageBuanRepository buan;
  late MockUsageCouponRepository coupons;
  late MockUsageProfileRepository profile;

  CardUsageViewModel vm() => CardUsageViewModel(opportunities: opportunities, buan: buan, coupons: coupons, profile: profile);

  setUp(() {
    opportunities = MockUsageOpportunityRepository();
    buan = MockUsageBuanRepository();
    coupons = MockUsageCouponRepository();
    profile = MockUsageProfileRepository();
    when(() => buan.wallet()).thenAnswer((_) async => const Failure<BuanWallet>(UnavailableException()));
    when(() => buan.myGifts()).thenAnswer((_) async => const Success(MyGiftsPage()));
    when(() => profile.discounts()).thenAnswer((_) async => const Success(<UserDiscount>[]));
    when(() => coupons.wallet()).thenAnswer((_) async => const Success(CouponWallet(balance: 40)));
  });

  test('saklı yanıt yüklenirken görünür; ağ yanıtı gelince yerini alır', () async {
    const saved = [WalletItem(id: 'eski', opportunityId: 'o1')];
    const fresh = [WalletItem(id: 'yeni', opportunityId: 'o1')];
    final network = Completer<ApiResult<List<WalletItem>>>();
    when(() => opportunities.cachedMine()).thenReturn(saved);
    when(() => opportunities.mine()).thenAnswer((_) => network.future);
    when(() => coupons.cachedWallet()).thenReturn(const CouponWallet(balance: 25));

    final model = vm();
    final loading = model.load();

    expect(model.deals, isA<ViewLoading<List<WalletItem>>>());
    expect(model.deals.dataOrPrevious, saved);
    expect(model.couponWallet.dataOrPrevious?.balance, 25);

    network.complete(const Success(fresh));
    await loading;
    expect(model.deals.dataOrNull, fresh);
    expect(model.couponWallet.dataOrNull?.balance, 40);
  });

  test('çocuk oturumu: veliye ait (kupon, indirim) ve izni kapalı kaynaklar istenmez; bölüm 403 ile kapanır', () async {
    final model = CardUsageViewModel(
      opportunities: opportunities,
      buan: buan,
      coupons: coupons,
      profile: profile,
      childAccess: () => const ChildAccess(isChild: true, permissions: {ChildPermission.gift}),
    );
    await model.load();
    verifyNever(() => coupons.wallet());
    verifyNever(() => profile.discounts());
    verifyNever(() => opportunities.mine());
    verifyNever(() => buan.wallet());
    verify(() => buan.myGifts()).called(1);
    expect((model.couponWallet as ViewError).error.code, ChildProfileCodes.parentRequired);
    expect((model.deals as ViewError).error.extras[ChildProfileCodes.permissionExtra], 'FIRSAT');
    expect(model.gifts, isA<ViewSuccess<List<MyGift>>>());
  });

  test('saklı yanıt yoksa iskelet: önceki değer yok', () async {
    when(() => opportunities.mine()).thenAnswer((_) async => const Success(<WalletItem>[]));

    final model = vm();
    final loading = model.load();

    expect(model.deals.dataOrPrevious, isNull);
    expect(model.discounts.dataOrPrevious, isNull);
    await loading;
    expect(model.deals, isA<ViewSuccess<List<WalletItem>>>());
  });

  test('beklenmeyen hata iskeleti döndürüp durmaz: hata durumuna geçer', () async {
    when(() => opportunities.mine()).thenAnswer((_) async => throw StateError('beklenmedik'));

    final model = vm();
    await model.load();

    expect(model.deals, isA<ViewError<List<WalletItem>>>());
    expect(model.couponWallet, isA<ViewSuccess<CouponWallet>>());
  });
}
