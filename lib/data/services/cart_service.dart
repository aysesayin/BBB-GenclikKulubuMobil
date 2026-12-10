import 'dart:math' as math;

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/services/benefits.dart';
import '../models/services/cart.dart';
import '../models/services/program_application.dart';

/// Mock modundaki demo kupon kodu (canlıda kodlar panelde tanımlanır).
abstract final class CartDemo {
  static const couponCode = 'GENC50';
  static const couponAmount = 50;
}

/// Sepet, kontenjan rezervi, indirim/kupon ve ödeme başlatma.
class CartService {
  CartService(this._client);

  final DioClient _client;

  Future<ApiResult<Cart>> cart() => _client.get(ApiEndpoints.cart, parse: (d) => Cart.fromJson(Json.map(d)));

  Future<ApiResult<CartHold>> hold(ApplicationSubmission s) => _client.post(
        ApiEndpoints.cartHold,
        body: {
          'itemId': s.programId,
          'sessionId': ?s.sessionId,
          'participantId': s.participantId,
          'swimConfirmed': s.swimConfirmed,
          'groupId': ?s.groupId,
          if (s.declarations.isNotEmpty) 'declarations': s.declarations.toList(),
          if (s.answers.isNotEmpty) 'answers': s.answers,
          if (s.consents.isNotEmpty) 'consents': s.consents,
        },
        parse: (d) => CartHold.fromJson(Json.map(d)),
      );

  /// Kayıt öncesi denetim (mükerrer / çakışan / yakın saatli kayıt). Mock'ta denetim yok.
  /// [sessionId] yalnız SEANS modelinde verilir (seçilen seans).
  Future<ApiResult<Precheck>> precheck({
    required String programId,
    required String participantId,
    String? groupId,
    String? sessionId,
  }) async => const Success(Precheck());

  Future<ApiResult<void>> removeItem(String id) => _client.delete(ApiEndpoints.cartItem(id), parse: Json.ignore);

  Future<ApiResult<void>> clear() => _client.delete(ApiEndpoints.cart, parse: Json.ignore);

  Future<ApiResult<List<EligibleDiscount>>> discounts() =>
      _client.get(ApiEndpoints.discounts, parse: (d) => Json.list(d, EligibleDiscount.fromJson));

  Future<ApiResult<CouponWallet>> coupons() =>
      _client.get(ApiEndpoints.coupons, parse: (d) => CouponWallet.fromJson(Json.map(d)));

  /// Kupon kodu önizlemesi. Mock sözleşmesinde uç yok: yalnız [CartDemo.couponCode] geçerlidir; kapsam
  /// ([programId], [childId]) yalnız canlıda kullanılır.
  Future<ApiResult<CouponCheck>> verifyCoupon(String code, {required num amount, String? programId, String? childId}) async {
    if (code.trim().toUpperCase() != CartDemo.couponCode) return const Success(CouponCheck(valid: false));
    return Success(CouponCheck(valid: true, discount: math.min(CartDemo.couponAmount, amount)));
  }

  /// [joinWaitlist] → yer tutulamayan kalem bekleme listesine yazılır (kullanıcı onayıyla).
  /// [couponCode] → önizlemesi geçerli kupon kodu (canlı `kuponKodu`).
  Future<ApiResult<CheckoutResult>> checkout({
    required String? discountId,
    required bool useCoupon,
    required String idempotencyKey,
    bool joinWaitlist = false,
    String? couponCode,
  }) =>
      _client.post(
        ApiEndpoints.checkout,
        body: {'discountId': discountId, 'useCoupon': useCoupon, 'joinWaitlist': joinWaitlist, 'couponCode': ?couponCode},
        headers: {'Idempotency-Key': idempotencyKey},
        parse: (d) => CheckoutResult.fromJson(Json.map(d)),
      );
}
