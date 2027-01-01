import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/card_palette.dart';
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

  const kod = {'kod': 'eyJ5dWsi.c2lnbmF0dXJl', 'kisaKod': '004213', 'gecerlilik': '2026-12-01T10:01:00Z', 'sunucuZamani': '2026-12-01T10:00:00Z'};

  group('MemberCardMappers', () {
    test('profil → kart yüzü: ad soyad; üye no canlıda yok (ekranda gizlenir), nitelik yoksa personel değil', () {
      final c = MemberCardMappers.card({'id': 'v1', 'ad': 'Ayşe', 'soyad': 'Su'});
      expect(c.fullName, 'Ayşe Su');
      expect((c.memberNo, c.maskedTckn, c.staff), ('', null, false));
      // Kullanıcı kodu claim'i gelmediyse kartta kod satırı yok (iç kimlik `id` gösterilmez).
      expect((c.userCode, c.displayUserCode), ('', null));
    });

    test('profil → kart bilgileri: kullanıcı kodu, maskeli TC, doğum tarihi, katılış', () {
      final c = MemberCardMappers.card({
        'id': '8f3c2a1e-5b7d-4c9a-9e21-4d6f0b8a3c17',
        'kullaniciKodu': 'K7M2X9PA',
        'ad': 'Ayşe',
        'soyad': 'Su',
        'tcNoMaskeli': '123*****901',
        'dogumTarihi': '2007-04-23',
        'olusturmaTarihi': '2025-09-14T10:32:00Z',
        'durum': 'AKTIF',
        'telefonMaskeli': '0555***2233',
        'epostaMaskeli': 'ib****@example.com',
      });
      expect((c.userCode, c.displayUserCode), ('K7M2X9PA', 'K7M2-X9PA'));
      expect(c.maskedTckn, '123*****901');
      expect(c.birthDate, DateTime(2007, 4, 23));
      expect(c.memberSince, DateTime.utc(2025, 9, 14, 10, 32).toLocal());
      expect(c.status, MemberStatus.active);
      expect((c.phoneMasked, c.emailMasked), ('0555***2233', 'ib****@example.com'));
      expect(MemberCardMappers.card({'ad': 'A', 'durum': 'ASKIDA'}).status, MemberStatus.suspended);
      expect(MemberCardMappers.card({'ad': 'A', 'durum': 'YASAKLI'}).status, MemberStatus.banned);
      expect(MemberCardMappers.card({'ad': 'A'}).status, MemberStatus.unknown);
    });

    test('personel niteliği (site personelMi): personel ve personel:{kurum} sayılır, yakını ve diğerleri sayılmaz', () {
      expect(MemberCardMappers.isStaff(['personel']), isTrue);
      expect(MemberCardMappers.isStaff(['ogrenci', 'personel:buski']), isTrue);
      expect(MemberCardMappers.isStaff(['personel_yakini:buski']), isFalse);
      expect(MemberCardMappers.isStaff(['personel_yakini', 'ogrenci', 'engelli', 'personelx', 'eski_personel']), isFalse);
      expect(MemberCardMappers.isStaff(const []), isFalse);
      expect(MemberCardMappers.card({'ad': 'A', 'nitelikler': ['personel:buski']}).staff, isTrue);
      expect(MemberCardMappers.card({'ad': 'A', 'nitelikler': ['personel_yakini:bbb']}).staff, isFalse);
      // Liste dışı biçim (null, metin olmayan öğe) kartı düşürmez.
      expect(MemberCardMappers.card({'ad': 'A', 'nitelikler': null}).staff, isFalse);
      expect(MemberCardMappers.card({'ad': 'A', 'nitelikler': [1, 'personel']}).staff, isTrue);
    });

    test('kart rengi: kartRengi kodu; alan yoksa (eski sunucu) ya da kod bilinmiyorsa Bursa yeşili', () {
      expect(MemberCardMappers.card({'ad': 'A', 'kartRengi': 'LACIVERT'}).cardColor, CardColor.navy);
      for (final v in [null, '', 'PEMBE', 'lacivert', 7]) {
        expect(MemberCardMappers.card({'ad': 'A', 'kartRengi': v}).cardColor, CardColor.bursa, reason: '$v');
      }
      expect(MemberCardMappers.card({'ad': 'A'}).cardColor, CardColor.bursa);
      // Zarflı (mock) model aynı kodu taşır.
      const card = DigitalCard(firstName: 'A', memberNo: '', cardColor: CardColor.night);
      expect(card.toJson()['cardColor'], 'GECE');
      expect(DigitalCard.fromJson(card.toJson()).cardColor, CardColor.night);
      expect(DigitalCard.fromJson(const {'firstName': 'A', 'memberNo': ''}).cardColor, CardColor.bursa);
      expect(DigitalCard.fromJson(const {'firstName': 'A', 'memberNo': '', 'cardColor': 'YENI'}).cardColor, CardColor.bursa);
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

    Future<DioClient> client({bool cardCodeLive = true, bool cardColorLive = true}) async {
      SharedPreferences.setMockInitialValues({});
      calls = [];
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            calls.add(o);
            final body = switch ((o.method, o.path)) {
              ('GET', '/profil') => {'id': 'v1', 'ad': 'Ayşe', 'soyad': 'Su'},
              ('PUT', '/profil/kart-rengi') when cardColorLive => o.data,
              ('POST', '/kartim/kod') when cardCodeLive => kod,
              ('POST', '/tesis-girisi') => {
                'girisId': 'g1',
                'tesisId': 't-1',
                'tesisAdi': 'Gençlik Merkezi',
                'gun': '2026-12-07',
                'buanPuani': 40,
                'onayBekleyenBuanPuani': 0,
              },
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

    test('kart profilden; her kod POST kartim/kod ile yeni üretilir', () async {
      final s = LiveCardService(await client());

      expect((await s.card()).dataOrNull?.fullName, 'Ayşe Su');
      expect((await s.token()).dataOrNull?.pin, '004213');
      await s.token();
      expect(calls.where((c) => c.method == 'POST' && c.path == '/kartim/kod'), hasLength(2));
    });

    test('kart rengi PUT profil/kart-rengi {kartRengi}; sonra profil yeniden okunur (çevrimdışı kopya tazelensin)', () async {
      final s = LiveCardService(await client());
      expect(await s.setColor(CardColor.navy), isA<Success<void>>());
      final put = calls.singleWhere((c) => c.method == 'PUT');
      expect(put.path, '/profil/kart-rengi');
      expect(put.data, {'kartRengi': 'LACIVERT'});
      await pumpEventQueue();
      expect(calls.where((c) => c.method == 'GET' && c.path == '/profil'), hasLength(1));
    });

    test('kart rengi ucu sunucuda yoksa (404) "kullanılamıyor" hatası; profil yeniden okunmaz', () async {
      final s = LiveCardService(await client(cardColorLive: false));
      expect((await s.setColor(CardColor.navy)).errorOrNull, isA<UnavailableException>());
      await pumpEventQueue();
      expect(calls.where((c) => c.method == 'GET'), isEmpty);
    });

    test('merkeze geliş: QR adresindeki t/k + konum ve doğruluk tesis-girisi gövdesinde; sonuç tesis adı ve puan', () async {
      final s = LiveCardService(await client());
      final r = await s.checkIn(
        rotatingToken: 'https://genclik.bursa.bel.tr/merkez-giris#t=t-1&k=ABC123',
        geo: const GeoPoint(40.2, 29.0, accuracy: 12),
      );
      expect(r.dataOrNull?.placeName, 'Gençlik Merkezi');
      expect(r.dataOrNull?.buan, 40);
      final post = calls.singleWhere((c) => c.path == '/tesis-girisi');
      expect(post.data, {'tesisId': 't-1', 'kod': 'ABC123', 'enlem': 40.2, 'boylam': 29.0, 'dogruluk': 12.0});
    });

    test('merkeze geliş: tanınmayan QR ya da konumsuz istek sunucuya gitmez', () async {
      final s = LiveCardService(await client());
      final bad = await s.checkIn(rotatingToken: 'rastgele', geo: const GeoPoint(1, 1));
      expect(bad.errorOrNull?.code, 'tesis_girisi.kod_gecersiz');
      final noGeo = await s.checkIn(rotatingToken: '{"tesisId":"t-1","kod":"K"}');
      // İstemcinin kendi kodu: sunucunun `tesis_girisi.konum_tanimsiz`i (tesisin konumu tanımsız) başka bir durum.
      expect(noGeo.errorOrNull?.code, GeoPoint.requiredCode);
      expect(calls.where((c) => c.path == '/tesis-girisi'), isEmpty);
      expect(LiveCardService.parseFacilityQr('https://x.test/merkez-giris?t=a&k=b'), (facilityId: 'a', code: 'b'));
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
