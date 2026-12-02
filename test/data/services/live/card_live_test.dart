import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/card_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/card_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_card_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/member_card_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockCardService extends Mock implements CardService {}

class _MockSecureStorage extends Mock implements SecureStorage {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const kod = {
    'kod': 'eyJ5dWsi.c2lnbmF0dXJl',
    'kisaKod': '004213',
    'gecerlilik': '2026-12-01T10:01:00Z',
    'sunucuZamani': '2026-12-01T10:00:00Z',
  };

  group('MemberCardMappers', () {
    test('profil → kart yüzü: ad soyad; üye no ve seviye canlıda yok (ekranda gizlenir)', () {
      final c = MemberCardMappers.card({'id': 'v1', 'ad': 'Ayşe', 'soyad': 'Su'});
      expect(c.fullName, 'Ayşe Su');
      expect((c.memberNo, c.level, c.maskedTckn), ('', 0, null));
    });

    test('kartim/kod → QR değeri + 6 haneli kod; ömrün yarısında yenilenir (sunucu saatiyle)', () {
      final t = MemberCardMappers.token(kod);
      expect((t.token, t.pin, t.ttlSeconds), ('eyJ5dWsi.c2lnbmF0dXJl', '004213', 30));
      // Eski sunucu ömür bildirmezse varsayılan 60 sn.
      expect(MemberCardMappers.token({'kod': 'x', 'kisaKod': '1'}).ttlSeconds, 30);
    });
  });

  group('LiveCardService', () {
    late List<RequestOptions> calls;

    Future<DioClient> client({bool cardCodeLive = true}) async {
      SharedPreferences.setMockInitialValues({});
      calls = [];
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            calls.add(o);
            final body = switch ((o.method, o.path)) {
              ('GET', '/profil') => {'id': 'v1', 'ad': 'Ayşe', 'soyad': 'Su'},
              ('POST', '/kartim/kod') when cardCodeLive => kod,
              _ => null,
            };
            if (body == null) {
              final res = Response<Object?>(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404});
              return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
            }
            h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
          },
        ),
      );
      return DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
    }

    test('kart profilden; her kod POST kartim/kod ile yeni üretilir; QR Okut (BUAN) canlıda yok', () async {
      final s = LiveCardService(await client());

      expect((await s.card()).dataOrNull?.fullName, 'Ayşe Su');
      expect((await s.token()).dataOrNull?.pin, '004213');
      await s.token();
      expect(calls.where((c) => c.method == 'POST' && c.path == '/kartim/kod'), hasLength(2));

      final scan = await s.checkIn(rotatingToken: 'x');
      expect((scan as Failure<QrCheckInResult>).error, isA<UnavailableException>());
      expect(calls.where((c) => c.path.contains('buan')), isEmpty);
    });

    test('kartim/kod canlıda yoksa (404) "çok yakında"; kart yüzü yine profilden', () async {
      final s = LiveCardService(await client(cardCodeLive: false));

      expect((await s.card()).dataOrNull?.fullName, 'Ayşe Su');
      final t = await s.token();
      expect((t as Failure<CardToken>).error, isA<UnavailableException>());
    });
  });

  test('canlı depo: kısa ömürlü kod saklanmaz, çevrimdışıyken eski kod gösterilmez', () async {
    final service = _MockCardService();
    final secure = _MockSecureStorage();
    when(service.token).thenAnswer((_) async => const Success(CardToken(token: 't', pin: '004213')));

    final repo = CardRepositoryImpl(service, secure, keepOfflinePin: false);

    expect((await repo.token()).dataOrNull?.pin, '004213');
    expect(await repo.lastPin(), isNull);
    verifyNever(() => secure.saveCardPin(any()));
    verifyNever(() => secure.lastCardPin);
  });
}
