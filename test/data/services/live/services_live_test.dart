import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_application_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_facility_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/services_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fikstürler DTO kodundan türetildi (assets/live_fixtures/services); kişisel veri içermez.
Object? fx(String name) => jsonDecode(File('assets/live_fixtures/services/$name.json').readAsStringSync());
Map<String, dynamic> fxMap(String name) => (fx(name) as Map).cast<String, dynamic>();
List<Map<String, dynamic>> fxList(String name) => LiveJson.maps(fx(name) is Map ? fxMap(name)['kayitlar'] : fx(name));

const program = '0193b000-0000-7000-8000-000000000011';
const self = '01930000-0000-7000-8000-000000000901';
const child = '01930000-0000-7000-8000-000000000902';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('eşleyiciler', () {
    test('tesisler → PoolCatalog (yüzme branşlı tesisler)', () {
      final c = FacilityMappers.poolCatalog(fxList('tesisler'));
      expect(c.items.map((p) => p.name), ['Fethiye Yüzme Havuzu', 'Mihraplı Yüzme Havuzu']);
      expect(c.items.first.district, 'Nilüfer');
      expect(c.items.first.typeLabel, 'Yüzme · Su Topu');
      expect(c.ageRules.minAge, 6); // model varsayılanı
    });

    test('programlar → ServiceItem (fiyat birimi kategori koduna göre)', () {
      final items = fxList('programlar').map((j) => FacilityMappers.serviceItem(j, facilityId: 'f1')).toList();
      expect(items[0].priceUnit, PriceUnit.session);
      expect(items[0].price, 100);
      expect(items[0].icon, 'wave');
      expect(items[0].tags, containsAll(['Serbest Yüzme', 'Güz 2026', '20 / 60'])); // dolu / toplam (kalan 40)
      expect(items[1].priceUnit, PriceUnit.term);
      expect(items[1].icon, 'cap');
      expect(items[2].isFree, isTrue);
      expect(items[2].icon, 'tennis');
    });

    test('takvim + program + profil → SessionWeek', () {
      final w = SessionMappers.week(
        programId: program,
        takvim: fxList('takvim'),
        program: fxMap('program_detay'),
        profile: fxMap('profil'),
        children: fxList('cocuklar'),
        from: DateTime(2026, 10, 12),
        to: DateTime(2026, 10, 18),
      );
      expect(w.facilityName, 'Fethiye Yüzme Havuzu');
      expect(w.rules.requiresSwimConfirmation, isTrue);
      expect(w.rules.minAge, 6);
      expect(w.days.map((d) => d.status), [DayStatus.open, DayStatus.maintenance]); // 29 Ekim aralık dışı
      expect(w.slots.length, 3); // diğer programın seansı elendi
      final male = w.slots[0], full = w.slots[1], holiday = w.slots[2];
      expect(male.start, DateTime(2026, 10, 12, 8));
      expect(male.gender, Gender.male);
      expect(full.status, SlotStatus.full);
      expect(holiday.status, SlotStatus.holiday);
      expect(w.participants.map((p) => p.id), [self, child]);
      expect(w.participants.first.gender, Gender.female);
      expect(w.participants.last.age, 9);
      expect(w.viewerGender, Gender.female);
    });

    test('spor-dallari + donemler + kategoriler + programlar → SportsCatalog', () {
      final c = SportsMappers.catalog(
        sporDallari: fxList('spor_dallari'),
        donemler: fxList('donemler'),
        kategoriler: fxList('kategoriler'),
        programlar: fxList('programlar'),
      );
      expect(c.terms.map((t) => t.label), ['Güz 2026', 'Kış 2027']);
      expect(c.ageGroups.map((a) => a.label), ['6+ yaş', '6–9 yaş', '18+ yaş']);
      final swim = c.branches.firstWhere((b) => b.name == 'Yüzme');
      expect(swim.offers.length, 2);
      expect(swim.offers.first.termId, '0193e000-0000-7000-8000-000000000301');
      expect(swim.offers.first.ageGroupId, 'age-6-x');
      expect(swim.offers.first.left, 40);
      final tennis = c.branches.firstWhere((b) => b.name == 'Tenis');
      expect(tennis.offers.single.left, 0);
    });

    test('rezervasyon → Cart / yer tut → CartHold', () {
      final exp = DateTime.utc(2026, 10, 16, 15, 5);
      final cart = CartMappers.cart(fxMap('rezervasyon'), expiresAt: exp);
      expect(cart.items.single.title, 'Serbest Yüzme Seansı');
      expect(cart.items.single.forSelf, isTrue);
      expect(cart.items.single.start, DateTime(2026, 10, 16, 18));
      expect(cart.expiresAt, exp);
      expect(CartMappers.cart(const {'kalemler': []}, expiresAt: exp).expiresAt, isNull);

      final hold = CartMappers.hold(fxMap('rezervasyon_yer_tut'), now: DateTime(2026, 10, 16, 18));
      expect(hold.cartItemId, '01931000-0000-7000-8000-000000000502');
      expect(hold.expiresAt, exp);
    });

    test('yer tutulamayan kalem: rezervasyonBitis yok → waitlist; KONTENJAN_DOLDU kalem sayaç taşımaz', () {
      final hold = CartMappers.hold({'kalemId': 'k1', 'rezervasyonBitis': null}, now: DateTime(2026, 10, 16, 18));
      expect(hold.waitlist, isTrue);
      expect(hold.expiresAt, isNull);

      final j = fxMap('rezervasyon');
      final kalem = Map<String, dynamic>.from((j['kalemler'] as List).single as Map)
        ..['kalemDurumu'] = 'KONTENJAN_DOLDU'
        ..['rezervasyonBitis'] = null;
      final cart = CartMappers.cart({...j, 'rezervasyonBitis': null, 'kalemler': [kalem]}, expiresAt: DateTime(2026, 10, 16, 18, 5));
      expect(cart.items.single.waitlist, isTrue);
      expect(cart.expiresAt, isNull);
    });

    test('program detayı + profil + çocuklar → ProgramApplication (grup, alan, soru tipleri, onay)', () {
      final a = ProgramApplicationMappers.application(fxMap('program_detay_basvuru'), profile: fxMap('profil'), children: fxList('cocuklar'));
      expect(a.programId, program);
      expect(a.left, 3);
      expect(a.waitlistOpen, isTrue);
      expect(a.requiresSwimConfirmation, isTrue); // SERBEST_YUZME
      expect(a.participants.map((p) => p.id), [self, child]);
      expect(a.participants.last.age, 9);

      final g = a.groups.first;
      expect((g.name, g.start, g.end, g.left, g.note), ('Sal-Per Akşam', '17:00', '18:30', 3, null));
      expect(g.days, [2, 4]);
      expect(g.matches(DateTime(2026, 10, 13, 17)), isTrue); // Salı 17:00
      expect(g.matches(DateTime(2026, 10, 13, 18)), isFalse);
      expect(a.groups.last.isFull, isTrue);
      expect(a.groups.last.note, 'Bone zorunlu');

      expect(a.fields.map((f) => (f.key, f.type, f.required, f.maxLength)), [
        ('VELI_TELEFONU', ApplicationFieldType.text, true, 20),
        ('KAN_GRUBU', ApplicationFieldType.choice, false, 10),
        ('soru:0193d000-0000-7000-8000-000000000201', ApplicationFieldType.yesNo, true, 500),
        ('soru:0193d000-0000-7000-8000-000000000202', ApplicationFieldType.choice, false, 500),
        ('soru:0193d000-0000-7000-8000-000000000203', ApplicationFieldType.text, false, 500),
      ]);
      expect(a.fields[1].options, ['0 Rh+', 'A Rh+']);
      expect(a.consents.map((c) => (c.id, c.required, c.hash)), [
        ('0193e000-0000-7000-8000-000000000301', true, 'a1b2'),
        ('0193e000-0000-7000-8000-000000000302', false, 'c3d4'),
      ]);

      final empty = ProgramApplicationMappers.application(fxMap('program_detay'));
      expect([...empty.groups, ...empty.fields, ...empty.consents, ...empty.participants], isEmpty);

      // kayitModeli: yalnız SEANS seçilen seansı satar (yoksa eski sunucu → dönemlik).
      expect(a.sessionSale, isFalse);
      expect(ProgramApplicationMappers.application({...fxMap('program_detay'), 'kayitModeli': 'SEANS'}).sessionSale, isTrue);
      expect(ProgramApplicationMappers.application({...fxMap('program_detay'), 'kayitModeli': 'DONEMLIK'}).sessionSale, isFalse);
    });

    test('on-denetim → Precheck (engel + uyarılar)', () {
      final p = ProgramApplicationMappers.precheck({
        'engel': {'kod': 'kayit.mukerrer', 'mesaj': 'Bu programa zaten kayıtlısın.', 'ekler': {}},
        'uyarilar': [
          {'kod': 'kayit.yakin_saat', 'mesaj': 'Aynı gün yakın saatte başka kaydın var.'},
        ],
      });
      expect(p.block?.code, 'kayit.mukerrer');
      expect(p.warnings.single.message, 'Aynı gün yakın saatte başka kaydın var.');
      expect(ProgramApplicationMappers.precheck({'engel': null, 'uyarilar': []}).block, isNull);
    });

    test('onayla + odeme/baslat → CheckoutResult; başarısız onay → ConflictException verisi', () {
      final ok = fxMap('rezervasyon_onayla');
      expect(CartMappers.failure(ok), isNull);
      expect(CartMappers.paymentPendingItem(ok)?['kayitId'], '01932000-0000-7000-8000-000000000601');
      final r = CartMappers.checkout(fxMap('odeme_baslat'), fallbackOrderId: 'k');
      expect(r.status, CheckoutStatus.pending3ds);
      expect(r.orderId, '01933000-0000-7000-8000-000000000701');
      expect(CartMappers.checkout(const {'basarili': true, 'odemeGerekmiyor': true}, fallbackOrderId: 'k').status, CheckoutStatus.paid);
      expect(CartMappers.checkout(const {'basarili': false, 'hataKodu': 'x'}, fallbackOrderId: 'k').status, CheckoutStatus.failed);

      final bad = CartMappers.failure(fxMap('rezervasyon_onayla_basarisiz'));
      expect(bad?.code, 'KONTENJAN_DOLDU');
      expect(bad?.message, 'Kontenjan doldu.');
    });

    test('indirimlerim / bakiyem + kuponlarim → sepet yardımları', () {
      final d = fxList('indirimlerim').map(CartMappers.discount).toList();
      expect(d[0].rate, 50);
      expect(d[0].usable, isTrue);
      expect(d[1].rate, 0); // TUTAR tipi oran taşımaz
      final w = CartMappers.wallet(bakiye: fxMap('bakiyem'), kuponlar: fxList('kuponlarim'));
      expect(w.balance, 30);
      expect(w.primaryAmountCoupon?.title, 'Telafi kuponu');
      expect(w.items[1].used, isTrue);
    });

    test('kayitlarim → Application (durum/ödeme/iptal türü)', () {
      final a = fxList('kayitlarim').map(ApplicationMappers.application).toList();
      expect(a[0].status, ApplicationStatus.approved);
      expect(a[0].paid, isTrue);
      expect(a[0].subtitle, 'Fethiye Yüzme Havuzu · 16.10.2026 · 18:00');
      expect(a[1].status, ApplicationStatus.pendingPayment);
      expect(a[1].paymentDueAt, DateTime.utc(2026, 10, 4, 10, 5));
      expect(a[1].cancelKind, CancelKind.cancel);
      expect(a[2].status, ApplicationStatus.waitlist);
      expect(a[2].note, 'Bekleme sırası: 2');
      expect(a[2].cancelKind, CancelKind.withdraw);
      expect(a[3].status, ApplicationStatus.cancelled);
      expect(a.where((x) => ApplicationMappers.matchesFilter(x, 'active')).length, 3);
      expect(a.where((x) => ApplicationMappers.matchesFilter(x, 'past')).single.id, a[3].id);
      // Giriş QR'ı yalnız onaylı kayıtta; listede gelmez, açılınca üretilir.
      expect(a.map((x) => x.ticketOnDemand), [true, false, false, false]);
      expect(a.every((x) => x.ticket == null), isTrue);
      final t = ApplicationMappers.ticket(fxMap('qr'));
      expect(t?.code, '5271');
      expect(t?.validUntil, DateTime.utc(2026, 10, 16, 18, 30));
      final nope = {'basarili': false, 'kod': null, 'hataKodu': 'kayit.odeme_bekliyor', 'mesaj': 'Ödeme tamamlanmadan QR üretilemez.'};
      expect(ApplicationMappers.ticket(nope), isNull);
      expect(ApplicationMappers.ticketFailure(nope), (code: 'kayit.odeme_bekliyor', message: 'Ödeme tamamlanmadan QR üretilemez.'));
    });

    test('odeme/baslat → CheckoutResult: başlatılamadıysa sunucu gerekçesi taşınır; tutar sıfırsa ödeme gerekmez', () {
      final failed = CartMappers.checkout({'basarili': false, 'mesaj': ' Rezervasyon süresi doldu. '}, fallbackOrderId: 'k');
      expect((failed.status, failed.message), (CheckoutStatus.failed, 'Rezervasyon süresi doldu.'));
      final free = CartMappers.checkout({'basarili': true, 'odemeGerekmiyor': true, 'uygulananIndirim': 120}, fallbackOrderId: 'k');
      expect((free.status, free.message, free.orderId), (CheckoutStatus.paid, null, 'k'));
    });
  });

  group('uyarlayıcılar (sahte Dio)', () {
    late List<RequestOptions> calls;

    /// [overrides]: (yöntem, yol) → yanıt; fikstür yerine kullanılır.
    Future<DioClient> client({Map<(String, String), Object?> overrides = const {}}) async {
      SharedPreferences.setMockInitialValues({});
      final cache = await CacheStore.create();
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
      calls = [];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            calls.add(o);
            final key = (o.method, o.path);
            final Object? body = overrides.containsKey(key) ? overrides[key] : switch (key) {
              ('GET', '/tesisler') => fx('tesisler'),
              ('GET', '/programlar') => fx('programlar'),
              ('GET', '/programlar/$program') => fx('program_detay'),
              ('GET', '/programlar/basvurulu') => fx('program_detay_basvuru'),
              ('GET', '/rezervasyon/on-denetim') => {
                'engel': null,
                'uyarilar': [
                  {'kod': 'kayit.yakin_saat', 'mesaj': 'Yakın saatte başka kaydın var.'},
                ],
              },
              ('GET', '/programlar/$program/takvim') => fx('takvim'),
              ('GET', '/spor-dallari') => fx('spor_dallari'),
              ('GET', '/donemler') => fx('donemler'),
              ('GET', '/kategoriler') => fx('kategoriler'),
              ('GET', '/profil') => fx('profil'),
              ('GET', '/profil/cocuklar') => fx('cocuklar'),
              ('GET', '/rezervasyon') => fx('rezervasyon'),
              ('POST', '/rezervasyon') => fx('rezervasyon_yer_tut'),
              ('DELETE', '/rezervasyon/kalem/01931000-0000-7000-8000-000000000502') => '',
              ('POST', '/rezervasyon/onayla') => fx('rezervasyon_onayla'),
              ('POST', '/odeme/baslat') => fx('odeme_baslat'),
              ('GET', '/odeme/01933000-0000-7000-8000-000000000701/durum') => fx('odeme_durum'),
              ('GET', '/indirimlerim') => fx('indirimlerim'),
              ('GET', '/bakiyem') => fx('bakiyem'),
              ('GET', '/kuponlarim') => fx('kuponlarim'),
              ('GET', '/kayitlarim') => fx('kayitlarim'),
              ('POST', '/kayitlarim/01932000-0000-7000-8000-000000000601/iptal') => '',
              ('POST', '/kayitlarim/01932000-0000-7000-8000-000000000601/qr') => fx('qr'),
              ('POST', '/kayitlarim/01932000-0000-7000-8000-000000000602/qr') => {
                'basarili': false,
                'hataKodu': 'kayit.odeme_bekliyor',
                'mesaj': 'Ödeme tamamlanmadan QR üretilemez.',
              },
              _ => null,
            };
            if (body == null) {
              final res = Response<Object?>(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404, 'kod': 'yok'});
              return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
            }
            h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
          },
        ),
      );
      return DioClient(dio: dio, cache: cache, envelope: false);
    }

    RequestOptions call(String method, String path) => calls.firstWhere((c) => c.method == method && c.path == path);

    test('katalog: pools / items / tennis doğru yol ve sorgu', () async {
      final s = LiveFacilityService(await client());
      final pools = await s.pools();
      expect((pools as Success<PoolCatalog>).data.items.length, 2);
      expect(call('GET', '/tesisler').queryParameters, {'sayfa': 1, 'boyut': 100});

      final items = await s.items('0193a000-0000-7000-8000-000000000001');
      expect(items.dataOrNull?.length, 3);
      expect(call('GET', '/programlar').queryParameters['tesisId'], '0193a000-0000-7000-8000-000000000001');

      calls.clear();
      final tennis = await s.tennisProducts();
      expect(tennis.dataOrNull?.map((t) => t.name), ['Serbest Yüzme Seansı', 'Yüzme Kursu 6-9 Yaş', 'Tenis Yetişkin Kursu']);
      expect(call('GET', '/programlar').queryParameters['sporDali'], 'tenis');
    });

    test('sessions: takvim?tarih=hafta ortası + detay + profil + çocuklar', () async {
      final s = LiveFacilityService(await client());
      final r = await s.sessions(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      final w = (r as Success<SessionWeek>).data;
      expect(call('GET', '/programlar/$program/takvim').queryParameters, {'tarih': '2026-10-15'});
      expect(w.slots.length, 3);
      expect(w.participants.length, 2);
      expect(w.title, 'Serbest Yüzme Seansı');
    });

    test('sportsCatalog: dört uç birleşir; joinWaitlist canlıda yok', () async {
      final s = LiveFacilityService(await client());
      final c = await s.sportsCatalog();
      expect(c.dataOrNull?.branches.length, 2);
      expect(call('GET', '/programlar').queryParameters['sadeceKayitAcik'], true);
      final w = await s.joinWaitlist(program, sessionId: 'x');
      expect((w as Failure).error, isA<NotFoundException>().having((e) => e.code, 'code', 'live.yok'));
    });

    test('sepet: yer tut (kendisi → cocukId yok, beyan) → cart rezerv bitişi → sil → onayla+ödeme', () async {
      final tracker = LivePaymentTracker();
      final s = LiveCartService(await client(), tracker: tracker, now: () => DateTime(2026, 10, 16, 18));
      final hold = await s.hold(const ApplicationSubmission(programId: program, participantId: self, sessionId: 'ses', swimConfirmed: true));
      expect(hold.dataOrNull?.cartItemId, '01931000-0000-7000-8000-000000000502');
      expect(hold.dataOrNull?.waitlist, isFalse);
      expect(call('POST', '/rezervasyon').data, {
        'programId': program,
        'beyanlar': {'YUZME_BILEN': 'true'},
      });

      await s.hold(const ApplicationSubmission(programId: program, participantId: child));
      expect(calls.where((c) => c.method == 'POST' && c.path == '/rezervasyon').last.data, {'programId': program, 'cocukId': child});
      // Oturumda kimlik yoksa profilden okunur; önbelleğe alınmaz (hesap değişebilir).
      expect(calls.where((c) => c.path == '/profil').length, 2);

      final cart = await s.cart();
      expect((cart as Success<Cart>).data.items.length, 1);
      expect(cart.data.expiresAt, DateTime.utc(2026, 10, 16, 15, 5));

      expect(await s.removeItem('01931000-0000-7000-8000-000000000502'), isA<Success<void>>());

      final r = await s.checkout(discountId: null, useCoupon: true, idempotencyKey: 'idem-1');
      final confirm = call('POST', '/rezervasyon/onayla');
      expect(confirm.headers['Idempotency-Key'], 'idem-1');
      // Bekleme listesine yalnız açık onayla düşülür.
      expect(confirm.data, {'beklemeyeDus': false, 'bakiyeKullan': true});
      final pay = call('POST', '/odeme/baslat');
      expect((pay.data as Map)['kayitId'], '01932000-0000-7000-8000-000000000601');
      expect((pay.data as Map)['redirectUri'], 'https://genclik.bursa.bel.tr/odeme/donus');
      expect(r.dataOrNull?.status, CheckoutStatus.pending3ds);
      expect(tracker.pendingPaymentId, '01933000-0000-7000-8000-000000000701');

      final wallet = await s.coupons();
      expect(wallet.dataOrNull?.balance, 30);
      expect((await s.discounts()).dataOrNull?.length, 2);
    });

    test('bekleme teklifleri: GET liste (BeklemeTeklifiDto); kabul / red POST (204)', () async {
      final s = LiveApplicationService(
        await client(
          overrides: {
            ('GET', '/bekleme-teklifleri'): [
              {
                'id': 't1',
                'kayitId': 'k1',
                'programId': 'p1',
                'programAdi': 'Yüzme Kursu',
                'tesisAdi': 'Fethiye Havuzu',
                'teklifTarihi': '2026-12-01T08:00:00Z',
                'sonYanitZamani': '2026-12-02T08:00:00Z',
                'grupId': null,
                'grupAdi': null,
              },
            ],
            ('POST', '/bekleme-teklifleri/t1/kabul'): '',
            ('POST', '/bekleme-teklifleri/t1/red'): '',
          },
        ),
        tracker: LivePaymentTracker(),
      );
      final offer = (await s.offers()).dataOrNull!.single;
      expect((offer.id, offer.applicationId, offer.title, offer.place, offer.group), ('t1', 'k1', 'Yüzme Kursu', 'Fethiye Havuzu', ''));
      expect(offer.deadline, DateTime.utc(2026, 12, 2, 8));
      expect(await s.respondOffer('t1', accept: true), isA<Success<void>>());
      expect(await s.respondOffer('t1', accept: false), isA<Success<void>>());
      expect([for (final c in calls) if (c.method == 'POST') c.path], ['/bekleme-teklifleri/t1/kabul', '/bekleme-teklifleri/t1/red']);
    });

    test('kupon kodu: kupon/dogrula {kod, tutar} önizleme; onaylamada kuponKodu', () async {
      final s = LiveCartService(
        await client(
          overrides: {
            ('POST', '/kupon/dogrula'): {'gecerli': true, 'indirimTutari': 75.0, 'mesaj': null},
          },
        ),
        tracker: LivePaymentTracker(),
      );
      final check = (await s.verifyCoupon(' GENC75 ', amount: 300)).dataOrNull!;
      expect((check.valid, check.discount, check.message), (true, 75.0, null));
      expect(call('POST', '/kupon/dogrula').data, {'kod': 'GENC75', 'tutar': 300});

      await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k1', couponCode: 'GENC75');
      expect(call('POST', '/rezervasyon/onayla').data, {'beklemeyeDus': false, 'bakiyeKullan': false, 'kuponKodu': 'GENC75'});
    });

    test('kupon kodu geçersiz: gecerli=false ve sunucunun mesajı', () async {
      final s = LiveCartService(
        await client(
          overrides: {
            ('POST', '/kupon/dogrula'): {'gecerli': false, 'indirimTutari': 0, 'mesaj': 'Kupon kodu geçersiz.'},
          },
        ),
        tracker: LivePaymentTracker(),
      );
      final check = (await s.verifyCoupon('X', amount: 100)).dataOrNull!;
      expect((check.valid, check.message), (false, 'Kupon kodu geçersiz.'));
    });

    test('hesap değişince önceki hesabın kimliği ve yer tutma süresi kullanılmaz', () async {
      // v0.41.5 `SepetDto`: `rezervasyonBitis` yok; süre son yer tutma yanıtından gelir.
      final cart = fxMap('rezervasyon')..remove('rezervasyonBitis');
      cart['kalemler'] = [for (final k in LiveJson.maps(cart['kalemler'])) Map.of(k)..remove('rezervasyonBitis')];
      var user = self;
      final s = LiveCartService(
        await client(overrides: {('GET', '/rezervasyon'): cart}),
        tracker: LivePaymentTracker(),
        currentUserId: () => user,
      );
      await s.hold(const ApplicationSubmission(programId: program, participantId: self));
      expect((await s.cart()).dataOrNull?.expiresAt, isNotNull);

      user = child; // çıkış → başka hesapla giriş; bu kişi kendisi için başvuruyor
      expect((await s.cart()).dataOrNull?.expiresAt, isNull);
      await s.hold(const ApplicationSubmission(programId: program, participantId: child));
      await s.precheck(programId: program, participantId: child);

      final holds = [for (final c in calls) if (c.method == 'POST' && c.path == '/rezervasyon') c.data];
      expect(holds, [
        {'programId': program},
        {'programId': program},
      ]);
      expect(calls.where((c) => c.path == '/rezervasyon/on-denetim').last.queryParameters, {'programId': program});
      expect(calls.where((c) => c.path == '/profil'), isEmpty); // kimlik oturumdan
    });

    test('başvuru bilgileri: program detayı + profil + çocuklar (önbelleksiz); ön denetim sorgusu', () async {
      final f = LiveFacilityService(await client());
      final a = (await f.programApplication('basvurulu')).dataOrNull!;
      expect(a.groups, hasLength(2));
      expect(a.participants, hasLength(2));
      expect(calls.map((c) => c.path), containsAll(['/programlar/basvurulu', '/profil', '/profil/cocuklar']));

      final s = LiveCartService(await client(), tracker: LivePaymentTracker());
      final pc = await s.precheck(programId: program, participantId: child, groupId: 'g1');
      expect(call('GET', '/rezervasyon/on-denetim').queryParameters, {'programId': program, 'cocukId': child, 'grupId': 'g1'});
      expect(pc.dataOrNull?.warnings.single.code, 'kayit.yakin_saat');
      await s.precheck(programId: program, participantId: self);
      expect(calls.where((c) => c.path == '/rezervasyon/on-denetim').last.queryParameters, {'programId': program});
      // SEANS modeli: seçilen seans sorguya eklenir (yoksa sunucu `seans.gerekli` engeli döner).
      await s.precheck(programId: program, participantId: self, sessionId: 'ses');
      expect(calls.where((c) => c.path == '/rezervasyon/on-denetim').last.queryParameters, {'programId': program, 'seansId': 'ses'});
    });

    test('yer tutma gövdesi: grup, yanıtlar, onay hash\'leri, beyanlar; boş sözlükler gönderilmez; onayda bekleme onayı', () async {
      final s = LiveCartService(await client(), tracker: LivePaymentTracker(), now: () => DateTime(2026, 10, 16, 18));
      await s.hold(
        const ApplicationSubmission(
          programId: program,
          participantId: child,
          sessionId: 'ses',
          groupId: 'g1',
          answers: {'VELI_TELEFONU': '05550000000', 'soru:q1': 'EVET'},
          consents: {'m1': 'a1b2'},
          health: true,
          parentConsent: true,
          swimConfirmed: true,
        ),
      );
      expect(call('POST', '/rezervasyon').data, {
        'programId': program,
        'cocukId': child,
        'grupId': 'g1',
        'beyanlar': {'SAGLIK_BEYANI': 'true', 'VELI_IZNI': 'true', 'YUZME_BILEN': 'true'},
        'basvuruYanitlari': {'VELI_TELEFONU': '05550000000', 'soru:q1': 'EVET'},
        'onayKabulleri': {'m1': 'a1b2'},
      });

      // SEANS modelinde seçilen seans `seansId` olarak gider; dönemlikte gönderilmez (yukarıda, sunucu 400 verirdi).
      await s.hold(const ApplicationSubmission(programId: program, participantId: self, sessionId: 'ses', sessionSale: true));
      expect(calls.where((c) => c.method == 'POST' && c.path == '/rezervasyon').last.data, {'programId': program, 'seansId': 'ses'});

      await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k', joinWaitlist: true);
      expect(call('POST', '/rezervasyon/onayla').data, {'beklemeyeDus': true, 'bakiyeKullan': false});
    });

    test('ödeme başlatıcı: dış tarayıcı + durum yoklama → success', () async {
      final tracker = LivePaymentTracker()..pendingPaymentId = '01933000-0000-7000-8000-000000000701';
      Uri? opened;
      final launcher = LivePaymentLauncher(
        await client(),
        tracker: tracker,
        opener: (u) async {
          opened = u;
          return true;
        },
        interval: Duration.zero,
      );
      expect(await launcher.open('https://pos.example.test/3d/x'), PaymentOutcome.success);
      expect(opened.toString(), 'https://pos.example.test/3d/x');
      expect(call('GET', '/odeme/01933000-0000-7000-8000-000000000701/durum'), isNotNull);
      expect(await launcher.open('bozuk'), PaymentOutcome.failed);
    });

    test('başvurular: liste süzgeci istemcide, iptal 204, QR üretimi', () async {
      final s = LiveApplicationService(await client(), tracker: LivePaymentTracker());
      final all = await s.list();
      expect(all.dataOrNull?.length, 4);
      expect(call('GET', '/kayitlarim').queryParameters, isEmpty);
      expect((await s.list(status: 'active')).dataOrNull?.length, 3);
      final c = await s.cancel('01932000-0000-7000-8000-000000000601');
      expect(c.dataOrNull?.status, ApplicationStatus.cancelled);
      expect((await s.ticket('01932000-0000-7000-8000-000000000601')).dataOrNull?.qrToken, 'GK-7F3A9C2E5271');
      final noQr = await s.ticket('01932000-0000-7000-8000-000000000602');
      final e = (noQr as Failure<ApplicationTicket>).error;
      expect(e, isA<ConflictException>());
      expect((e.code, e.serverMessage), ('kayit.odeme_bekliyor', 'Ödeme tamamlanmadan QR üretilemez.'));
    });

    test('başvurular: "Öde" → odeme/baslat {kayitId, redirectUri}; 3D Secure kimliği ödeme yoklamasına aktarılır', () async {
      final tracker = LivePaymentTracker();
      final s = LiveApplicationService(await client(), tracker: tracker);
      final r = await s.pay('01932000-0000-7000-8000-000000000602');
      expect(call('POST', '/odeme/baslat').data, {'kayitId': '01932000-0000-7000-8000-000000000602', 'redirectUri': ApiConfig.paymentReturnUrl});
      expect(r.dataOrNull?.status, CheckoutStatus.pending3ds);
      expect(r.dataOrNull?.paymentUrl, isNotNull);
      expect(tracker.pendingPaymentId, r.dataOrNull?.orderId);
    });
  });
}
