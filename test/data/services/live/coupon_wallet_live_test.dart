import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_coupon_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kartım › "Kartımla neler var" kupon kutucuğu: `bakiyem` ve `kuponlarim` aynı anda istenir; son yanıt cihazda
/// saklanır ve ağa çıkmadan okunur.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final pending = <String, RequestInterceptorHandler>{};
  final bodies = <String, Object?>{
    '/bakiyem': {'bakiye': 150},
    '/kuponlarim': [
      {'id': 'c1', 'kod': 'IADE1', 'tip': 'TUTAR', 'deger': 200, 'kalanTutar': 80, 'kullanilabilirMi': true},
    ],
  };

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    // İstekler elle yanıtlanır: hangisinin ötekini beklediği görülsün.
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) => pending[o.path] = h));
    return DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  }

  void answer(String path) {
    final h = pending.remove(path)!;
    h.resolve(Response<Object?>(requestOptions: RequestOptions(path: path), statusCode: 200, data: bodies[path]), true);
  }

  /// Dio isteği önleyiciye birkaç olay turunda ulaştırır: [count] istek bekleyene dek (en çok 50 tur) bekler.
  Future<void> settle(int count) async {
    for (var i = 0; i < 50 && pending.length < count; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  setUp(pending.clear);

  test('bakiye ve kuponlar birbirini beklemeden aynı anda istenir', () async {
    final s = LiveCouponService(await client());
    final wallet = s.wallet();
    await settle(2);

    expect(pending.keys, unorderedEquals(['/bakiyem', '/kuponlarim']));
    answer('/kuponlarim');
    answer('/bakiyem');
    final w = (await wallet).dataOrNull!;
    expect((w.balance, w.items.single.value), (150, 80));
  });

  test('saklı yanıt: ilk yüklemeden önce yok, sonra ağa çıkmadan okunur', () async {
    final s = LiveCouponService(await client());
    expect(s.cachedWallet(), isNull);

    final wallet = s.wallet();
    await settle(2);
    answer('/bakiyem');
    answer('/kuponlarim');
    expect(await wallet, isA<Success<Object?>>());

    final saved = s.cachedWallet()!;
    expect(pending, isEmpty);
    expect((saved.balance, saved.items.single.value), (150, 80));
  });
}
