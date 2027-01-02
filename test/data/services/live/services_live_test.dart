import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_application_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_facility_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_payment_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/payment_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/services_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session/view_model/session_rules.dart';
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
  test('katılımcı yaşı: 0 yaş korunur, yaş ve doğum tarihi yoksa bilinmiyor', () {
    int? age(Map<String, dynamic> j) => SessionMappers.participant({'id': 'c', 'ad': 'Can', ...j}, relation: Relation.child).age;
    expect(age({'yas': 0}), 0);
    expect(age({'dogumTarihi': DateTime.now().subtract(const Duration(days: 60)).toIso8601String()}), 0);
    expect(age({'yas': null}), isNull);
  });

  test('katılımcı çocuğun profil görseli: yalnız https, yoksa null', () {
    String? url(Object? v) =>
        SessionMappers.participant({'id': 'c', 'ad': 'Can', 'avatarUrl': v}, relation: Relation.child).avatarUrl;
    expect(url('https://hesap.test/c.webp'), 'https://hesap.test/c.webp');
    expect(url(null), isNull);
    expect(url('http://hesap.test/c.webp'), isNull);
  });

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

    test('dolu seansta yedek kontenjanı (yedekAcik) seans önceliği için okunur; yoksa kapalı', () {
      const day = {'tarih': '2026-10-12'};
      const s = {'id': 's1', 'baslangicSaati': '08:00:00', 'bitisSaati': '09:00:00', 'durum': 'DOLU', 'kontenjan': 10, 'kayitliSayisi': 10};
      expect(SessionMappers.slot(day, {...s, 'yedekAcik': true}).waitlistOpen, isTrue);
      expect(SessionMappers.slot(day, s).waitlistOpen, isFalse);
    });

    test('cinsiyet: seans (KARMA|BAY|BAYAN), katılımcı (ERKEK|KADIN|BELIRTILMEMIS), program (HEPSI|KARISIK)', () {
      expect(SessionMappers.gender('BAY'), Gender.male);
      expect(SessionMappers.gender('BAYAN'), Gender.female);
      expect(SessionMappers.gender('KARMA'), Gender.mixed);
      expect(SessionMappers.gender('ERKEK'), Gender.male);
      expect(SessionMappers.gender('KADIN'), Gender.female);
      expect(SessionMappers.gender('HEPSI'), Gender.mixed);
      expect(SessionMappers.gender('KARISIK'), Gender.mixed);
      expect(SessionMappers.gender('BELIRTILMEMIS'), Gender.unknown);
      expect(SessionMappers.gender(null), Gender.unknown);
      final w = SessionMappers.week(
        programId: program,
        takvim: fxList('takvim'),
        program: fxMap('program_detay'),
        profile: fxMap('profil'),
        children: fxList('cocuklar'),
        from: DateTime(2026, 10, 12),
        to: DateTime(2026, 10, 18),
      );
      // Bay seansı kadın katılımcıya cinsiyet kuralıyla kapanır (eskiden BAY tanınmaz, seans karma sayılırdı).
      final self = w.participants.first;
      expect(self.gender, Gender.female);
      final issues = evaluateRules(rules: w.rules, participant: self, slot: w.slots.first);
      expect(issues.map((i) => i.kind), contains(RuleIssueKind.gender));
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
      expect(cart.expiresAt, exp.toLocal());
      expect(CartMappers.cart(const {'kalemler': []}, expiresAt: exp).expiresAt, isNull);

      final hold = CartMappers.hold(fxMap('rezervasyon_yer_tut'));
      expect(hold.cartItemId, '01931000-0000-7000-8000-000000000502');
      expect(hold.expiresAt, exp.toLocal());
      // `sunucuZamani` ve `now` verilmezse serverTime boş kalır; canlı servis `Date` başlığından türettiği saati verir.
      expect(hold.serverTime, isNull);
      final withServer = CartMappers.hold({...fxMap('rezervasyon_yer_tut'), 'sunucuZamani': '2026-10-16T15:00:00Z'});
      expect(withServer.serverTime, DateTime.utc(2026, 10, 16, 15).toLocal());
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

    test('rezervasyon kalemi: cocukId → CartItem.childId (null/boş → kendi kaydı)', () {
      final j = fxMap('rezervasyon');
      final kalem = Map<String, dynamic>.from((j['kalemler'] as List).single as Map);
      String? childOf(Object? cocukId) => CartMappers.cart({
        ...j,
        'kalemler': [
          {...kalem, 'cocukId': cocukId},
        ],
      }).items.single.childId;
      expect(childOf(child), child);
      expect(childOf(null), isNull);
      expect(childOf(''), isNull);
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

      final term = ProgramApplicationMappers.application({
        ...fxMap('program_detay'),
        'donemAdi': 'Güz 2026',
        'baslangicTarihi': '2026-10-05',
        'bitisTarihi': '2026-12-25',
        'dersGunleri': [2, 4],
        'baslangicSaati': '17:00:00',
        'bitisSaati': '18:30:00',
      });
      expect((term.termName, term.start, term.end), ('Güz 2026', '17:00', '18:30'));
      expect(term.days, [2, 4]);
      expect((term.startsOn, term.endsOn), (DateTime(2026, 10, 5), DateTime(2026, 12, 25)));
      final empty = ProgramApplicationMappers.application(fxMap('program_detay'));
      expect([...empty.groups, ...empty.fields, ...empty.consents, ...empty.participants], isEmpty);

      // kayitModeli: yalnız SEANS seçilen seansı satar (yoksa eski sunucu → dönemlik).
      expect(a.sessionSale, isFalse);
      expect(ProgramApplicationMappers.application({...fxMap('program_detay'), 'kayitModeli': 'SEANS'}).sessionSale, isTrue);
      expect(ProgramApplicationMappers.application({...fxMap('program_detay'), 'kayitModeli': 'DONEMLIK'}).sessionSale, isFalse);
    });

    test('seansın cinsiyeti: kendi kuralı, "herkes" programınkini kaldırır, yoksa programınki', () {
      Gender of(Map<String, dynamic> g, [String? program]) =>
          ProgramApplicationMappers.group({'grupId': 'g', 'ad': 'A', ...g}, programGender: program).gender;
      expect(of({'cinsiyet': 'KADIN'}), Gender.female);
      expect(of({'cinsiyet': 'ERKEK'}, 'KADIN'), Gender.male);
      expect(of({'cinsiyet': null}, 'KADIN'), Gender.female);
      expect(of({'cinsiyet': null, 'cinsiyetHerkes': true}, 'KADIN'), Gender.mixed);
      expect(of({'cinsiyet': null}, 'HEPSI'), Gender.mixed);
      expect(of(const {}), Gender.mixed);
      final p = ProgramApplicationMappers.application({
        'id': 'p',
        'uygunluk': {'cinsiyetSiniri': 'HEPSI', 'minYas': 13},
        'sporDaliSlug': 'yuzme',
        'gruplar': [
          {'grupId': 'k', 'ad': 'Salı–Perşembe 20:00–21:00 · Kadın', 'cinsiyet': 'KADIN'},
          {'grupId': 'e', 'ad': 'Çarşamba–Cuma 20:00–21:00 · Erkek', 'cinsiyet': 'ERKEK'},
        ],
      });
      expect(p.groups.map((g) => g.gender), [Gender.female, Gender.male]);
      // Başvuru ekranındaki "Kendi adına başvuramazsın" için programın yaş aralığı ve dalı.
      expect((p.minAge, p.maxAge, p.sport), (13, null, 'yuzme'));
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

    test('on-denetim uygunluk engeli → nedenler (eylemiyle); boş mesajlı neden atılır', () {
      final p = ProgramApplicationMappers.precheck({
        'engel': {'kod': 'sepet.uygunsuz', 'mesaj': 'Katılım şartları sağlanmıyor.'},
        'uyarilar': [],
        'nedenler': [
          {'kod': 'uygunluk.belge_eksik', 'mesaj': 'Veli izin belgesi yüklenmeli.', 'eylem': 'belge-yukle:VELI_IZIN_BELGESI'},
          {'kod': 'uygunluk.yeterlilik', 'mesaj': '25 m yüzme eğitmen onayı gerekir.'},
          {'kod': 'uygunluk.kural', 'mesaj': ''},
        ],
      });
      expect(p.block?.code, 'sepet.uygunsuz');
      expect(p.reasons.map((r) => r.code), ['uygunluk.belge_eksik', 'uygunluk.yeterlilik']);
      expect(documentTypeOfAction(p.reasons.first.action), 'VELI_IZIN_BELGESI');
      expect(documentTypeOfAction(p.reasons.last.action), isNull);
      expect(documentTypeOfAction('beyan:REFAKATCI'), isNull);
      expect(documentTypeOfAction('belge-yukle:'), isNull);
      expect(ProgramApplicationMappers.precheck({'engel': null}).reasons, isEmpty);
    });

    test('şartlar → ProgramConditions: durum, beyanlar, belge eylemi, muafiyet, veli kaydı', () {
      final c = ConditionMappers.conditions(fxMap('program_sartlar'));
      expect(c.age, 9);
      expect(c.items.map((i) => i.type), ['YAS_ARALIGI', 'VELI_IZNI', 'SAGLIK_BEYANI', 'YETERLILIK']);
      expect(c.items.map((i) => i.status), [ConditionStatus.met, ConditionStatus.missing, ConditionStatus.missing, ConditionStatus.missing]);
      expect(c.feeExemption, 'ogrenci:lise');
      expect((c.parentRegistration, c.parentFee), (true, 50.0));
      expect(c.declarationCodes, {'REFAKATCI', 'SAGLIK_BEYANI'});

      final [age, parent, health, competence] = c.items;
      expect((age.required, age.satisfied({}), age.uploadType), (true, true, null));
      expect((parent.ageMin, parent.ageMax, parent.documentType, parent.declarationReplacesDocument), (6, 12, 'VELI_IZIN_BELGESI', true));
      expect(parent.declarations.single.text, startsWith('Velisi olarak'));
      expect(parent.uploadType, 'VELI_IZIN_BELGESI');
      expect(parent.satisfied({}), isFalse);
      expect(parent.satisfied({'REFAKATCI'}), isTrue, reason: 'belgeye denk beyanda tek kutu yeter');
      expect(health.satisfied({'REFAKATCI'}), isFalse);
      expect(health.satisfied({'SAGLIK_BEYANI'}), isTrue);
      expect(health.uploadType, isNull, reason: 'beyan eylemi belge yüklemesi değil');
      expect((competence.isCompetence, competence.required, competence.satisfied({'REFAKATCI', 'SAGLIK_BEYANI'})), (true, false, false));

      // Bağlamsız istek: durum yok; veli kaydı ve muafiyet yok.
      final bare = ConditionMappers.conditions({
        'yas': null,
        'maddeler': [
          {
            'kriterId': 'k',
            'tip': 'BECERI_BEYANI',
            'zorunlu': true,
            'baslik': 'Yüzme bilme beyanı',
            'durum': null,
            'beyanlar': [
              {'kod': 'YUZME_BILEN', 'metin': 'x'},
              {'kod': 'SAGLIK_BEYANI', 'metin': 'Panelde yazılan.', 'ozelMetin': true},
              {'kod': '', 'metin': 'boş kod atılır'},
            ],
          },
        ],
      });
      expect((bare.age, bare.feeExemption, bare.parentRegistration), (null, null, false));
      expect(bare.items.single.status, isNull);
      expect(bare.items.single.declarations.map((d) => (d.code, d.customText)), [
        ('YUZME_BILEN', false), // eski sunucu alanı göndermez
        ('SAGLIK_BEYANI', true),
      ]);
      expect(bare.items.single.uploadType, isNull);
    });

    test('veli eşliği: sepet kalemi ve kayıt; veli kaydı tek başına iptal edilemez', () {
      final base = LiveJson.maps(fxMap('rezervasyon')['kalemler']).first;
      expect(CartMappers.item(base).escort, Escort.none);
      expect(CartMappers.item({...base, 'eslikGrubuId': 'e1', 'veliKalemi': true}).escort, Escort.parent);
      expect(CartMappers.item({...base, 'eslikGrubuId': 'e1', 'veliKalemi': false}).escort, Escort.child);

      final kayit = fxList('kayitlarim').firstWhere((k) => k['durum'] == 'ONAYLANDI');
      final plain = ApplicationMappers.application(kayit);
      expect((plain.escort, plain.canCancel), (Escort.none, true));
      final parent = ApplicationMappers.application({...kayit, 'veliKaydiMi': true});
      expect((parent.escort, parent.canCancel), (Escort.parent, false));
      final kid = ApplicationMappers.application({...kayit, 'veliEsligi': true, 'veliKaydiId': 'v1'});
      expect((kid.escort, kid.canCancel), (Escort.child, true));
      expect(ApplicationMappers.application({...kayit, 'veliKaydiId': 'v1'}).escort, Escort.child);
    });

    test('onayla → ödeme bekleyen kalem; başarısız onay → ConflictException verisi', () {
      final ok = fxMap('rezervasyon_onayla');
      expect(CartMappers.failure(ok), isNull);
      expect(CartMappers.paymentPendingIds(ok), ['01932000-0000-7000-8000-000000000601']);
      final kalem = LiveJson.maps(ok['kalemler']).single;
      final pair = {
        ...ok,
        'kalemler': [
          kalem,
          {...kalem, 'kalemId': 'veli-kalem', 'kayitId': 'veli-kayit', 'veliKalemi': true},
          {...kalem, 'kalemId': 'ucretsiz', 'kayitId': 'ucretsiz-kayit', 'odemeBekliyor': false},
        ],
      };
      expect(CartMappers.paymentPendingIds(pair), ['01932000-0000-7000-8000-000000000601', 'veli-kayit']);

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
      expect(w.items.first.title, 'Telafi kuponu');
      expect(w.items[1].used, isTrue);
    });

    test('kayitlarim → Application (durum/ödeme/iptal türü)', () {
      final a = fxList('kayitlarim').map(ApplicationMappers.application).toList();
      expect(a[0].status, ApplicationStatus.approved);
      expect(a[0].paid, isTrue);
      expect(a[0].subtitle, 'Fethiye Yüzme Havuzu · 16.10.2026 · 18:00');
      expect(a[1].status, ApplicationStatus.pendingPayment);
      expect(a[1].paymentDueAt, DateTime.utc(2026, 10, 4, 10, 5).toLocal());
      expect(a[1].cancelKind, CancelKind.cancel);
      expect(a[2].status, ApplicationStatus.waitlist);
      expect(a[2].queuePosition, 2);
      expect(a[2].cancelKind, CancelKind.withdraw);
      expect(a[3].status, ApplicationStatus.cancelled);
      expect(a.where((x) => ApplicationMappers.matchesFilter(x, 'active')).length, 3);
      expect(a.where((x) => ApplicationMappers.matchesFilter(x, 'past')).single.id, a[3].id);
      // Bırakılan kayıt iptal sayılmaz (site gibi Geçmiş'te); kategori ve çocuk adına kayıt süzgeç içindir.
      final base = fxList('kayitlarim').first;
      final left = ApplicationMappers.application({...base, 'durum': 'BIRAKTI', 'kategoriAdi': ' Yüzme Kursu ', 'katilimciTipi': 'COCUGU'});
      expect((left.status, left.isActive, left.category, left.forChild), (ApplicationStatus.left, false, 'Yüzme Kursu', true));
      expect(ApplicationMappers.application({...base, 'kategoriAdi': ' ', 'katilimciTipi': 'KENDISI'}).category, isNull);
      // Ödeme tamamlanmadı: sunucuda durum IPTAL kalır ama iptal sayılmaz; "Yeniden dene" programın sayfasını açar.
      final half = ApplicationMappers.application({
        ...base,
        'durum': 'IPTAL',
        'odemeTamamlanmadi': true,
        'yenidenDenemeYolu': '/havuzlar/fethiye/bayan-gunluk',
      });
      expect((half.status, half.isActive, half.ticketOnDemand), (ApplicationStatus.paymentIncomplete, false, false));
      expect(half.retryLink, const AppLink(type: 'sessions', id: 'bayan-gunluk'));
      expect(
        ApplicationMappers.application({...base, 'durum': 'IPTAL', 'odemeTamamlanmadi': true}).retryLink,
        isNull,
        reason: 'program artık kayıt almıyor',
      );
      expect(ApplicationMappers.programLink('/spor-okullari/pinarbasi/voleybol'), const AppLink(type: 'event', id: 'voleybol'));
      expect(ApplicationMappers.programLink('/bilinmeyen', programId: 'p1'), const AppLink(type: 'event', id: 'p1'));
      // Kart kısayolları: takvim, yol tarifi, yeni dönem. Eksik bilgide null.
      final full = ApplicationMappers.application({
        ...base,
        'baslangicTarihi': '2027-01-05',
        'bitisTarihi': '2027-02-27',
        'baslangicSaati': '17:00:00',
        'bitisSaati': '19:30:00',
        'dersGunleri': [2, 4],
        'seansTarihi': null,
        'tesisAdresi': ' Osmangazi/Bursa ',
        'tesisEnlem': 40.2,
        'tesisBoylam': 29,
        'sonrakiProgramYolu': '/spor-okullari/mihrapli/yuzme-bahar',
      });
      expect(
        full.schedule,
        LessonSchedule(startsOn: DateTime(2027, 1, 5), endsOn: DateTime(2027, 2, 27), startTime: '17:00', endTime: '19:30', weekdays: const [2, 4]),
      );
      expect((full.placeName, full.placeAddress, full.placeLat, full.placeLng), ('Fethiye Yüzme Havuzu', 'Osmangazi/Bursa', 40.2, 29.0));
      expect(full.nextTermLink, const AppLink(type: 'event', id: 'yuzme-bahar'));
      final session = ApplicationMappers.schedule({
        'baslangicTarihi': '2026-10-01',
        'bitisTarihi': '2026-12-31',
        'seansTarihi': '2026-10-16',
        'baslangicSaati': '18:00:00',
        'bitisSaati': '19:00:00',
        'dersGunleri': [5],
      });
      expect((session?.startsOn, session?.endsOn, session?.weekdays.length), (DateTime(2026, 10, 16), DateTime(2026, 10, 16), 0));
      expect(ApplicationMappers.schedule({'baslangicTarihi': '2026-10-01', 'bitisTarihi': '2026-10-01'}), isNull);
      expect(ApplicationMappers.application({...base, 'sonrakiProgramYolu': '/bilinmeyen'}).nextTermLink, isNull);
      // Giriş QR'ı yalnız onaylı kayıtta; listede gelmez, açılınca üretilir.
      expect(a.map((x) => x.ticketOnDemand), [true, false, false, false]);
      expect(a.every((x) => x.ticket == null), isTrue);
      final t = ApplicationMappers.ticket(fxMap('qr'));
      expect(t?.code, '5271');
      expect(t?.validUntil, DateTime.utc(2026, 10, 16, 18, 30).toLocal());
      final nope = {'basarili': false, 'kod': null, 'hataKodu': 'kayit.odeme_bekliyor', 'mesaj': 'Ödeme tamamlanmadan QR üretilemez.'};
      expect(ApplicationMappers.ticket(nope), isNull);
      expect(ApplicationMappers.ticketFailure(nope), (code: 'kayit.odeme_bekliyor', message: 'Ödeme tamamlanmadan QR üretilemez.'));
    });

    test('odeme/baslat → PaymentStart: FORM/HTML ara sayfa, YONLENDIR adres, TAMAMLANDI, ücretsiz; eksikse null', () {
      final form = PaymentMappers.start(fxMap('odeme_baslat'))!;
      expect((form.kind, form.paymentId, form.attemptNo, form.pageKey), (
        PaymentStartKind.bankForm,
        '01933000-0000-7000-8000-000000000701',
        'GK2610161500AB12',
        'k3yAraSayfa_0123456789abcdef',
      ));
      // Üretilmiş tipte yönlendirme sayı gelebilir (3 = HTML).
      expect(PaymentMappers.start({'odemeId': 'o', 'yonlendirme': 3, 'denemeNo': 'n', 'araSayfaKey': 'a'})?.kind, PaymentStartKind.bankForm);
      final go = PaymentMappers.start({'odemeId': 'o', 'redirectUrl': 'https://pos.example.test/3d'})!;
      expect((go.kind, go.redirectUrl), (PaymentStartKind.redirect, 'https://pos.example.test/3d'));
      expect(PaymentMappers.start({'odemeId': 'o', 'yonlendirme': 'TAMAMLANDI'})?.kind, PaymentStartKind.completed);
      expect(PaymentMappers.start({'basarili': true, 'odemeGerekmiyor': true})?.kind, PaymentStartKind.free);
      expect(PaymentMappers.start({'basarili': false, 'mesaj': 'x'}), isNull);
      // FORM ama ara sayfa anahtarı yok → açılamaz.
      expect(PaymentMappers.start({'odemeId': 'o', 'yonlendirme': 'FORM', 'denemeNo': 'n'}), isNull);

      expect(PaymentMappers.summary(fxMap('odeme_taksit_secenekleri')).amount, 100);
      expect(PaymentMappers.status(fxMap('odeme_durum')), PaymentStatus.completed);
      expect(
        ['BEKLEMEDE', 'BASARISIZ', 'IADE_EDILDI', 'KISMI_IADE', 2, 'YENI'].map((d) => PaymentMappers.status({'durum': d})),
        [PaymentStatus.pending, PaymentStatus.failed, PaymentStatus.refunded, PaymentStatus.refunded, PaymentStatus.completed, PaymentStatus.unknown],
      );

      // Banka reddi (2026-12-23): durum BEKLEMEDE kalır, yer rezervasyonBitis'e kadar tutulur.
      final paid = PaymentMappers.state(fxMap('odeme_durum'));
      expect((paid.status, paid.retryable, paid.rejection, paid.holdUntil), (PaymentStatus.completed, false, null, null));
      final rejected = PaymentMappers.state(fxMap('odeme_durum_reddedildi'));
      expect((rejected.status, rejected.retryable, rejected.rejection), (PaymentStatus.pending, true, PaymentRejection.bankDeclined));
      expect(rejected.holdUntil!.isAtSameMomentAs(DateTime.utc(2026, 12, 23, 9, 15)), isTrue);
      expect(rejected.holdUntil!.isUtc, isFalse, reason: 'ekranda yerel saat');
      expect((rejected.isRejected, rejected.isClosed, rejected.isWaiting), (true, false, false));

      PaymentState of(Map<String, dynamic> j) => PaymentMappers.state({'durum': 'BEKLEMEDE', ...j});
      final noHold = of({'yenidenDenenebilir': true, 'redTuru': 'DOGRULANAMADI', 'rezervasyonBitis': null});
      expect((noHold.isRejected, noHold.rejection, noHold.holdUntil), (true, PaymentRejection.notVerified, null));
      expect(of({'yenidenDenenebilir': true, 'redTuru': 'YENI_TUR'}).rejection, PaymentRejection.other, reason: 'bilinmeyen → DIGER');
      final expired = of({'yenidenDenenebilir': false, 'redTuru': 'BAGLANTI'});
      expect((expired.isRejected, expired.isClosed, expired.isWaiting), (false, true, false));
      final waiting = of({});
      expect((waiting.isRejected, waiting.isClosed, waiting.isWaiting, waiting.rejection), (false, false, true, null));
      expect(PaymentMappers.state({'durum': 'BASARISIZ', 'redTuru': null}).isClosed, isTrue);

      expect(
        PaymentRejection.values.map((r) => PaymentRejection.parse('odeme.red_${r.wire.toLowerCase()}')),
        PaymentRejection.values,
        reason: 'kod = odeme.red_ + küçük harfli redTuru',
      );
      expect([PaymentRejection.parse(null), PaymentRejection.parse(''), PaymentRejection.parse('odeme.red_')], [null, null, null]);
      expect((PaymentRejection.isCode('odeme.red_diger'), PaymentRejection.isCode('kayit.rezervasyon_doldu')), (true, false));

      const card = CardInput(number: '4543600299100712', expiryMonth: 12, expiryYear: 2030, cvv: '123');
      expect(PaymentMappers.startBody('k', card: card), {
        'kayitId': 'k',
        'redirectUri': ApiConfig.paymentReturnUrl,
        'kart': {'kartNo': '4543600299100712', 'sonKullanmaAy': 12, 'sonKullanmaYil': 2030, 'cvv': '123', 'kartSahibi': null},
        'taksitSayisi': 1,
      });
      expect(PaymentMappers.startBody('k'), {'kayitId': 'k', 'redirectUri': ApiConfig.paymentReturnUrl});
      expect('$card', isNot(contains('4543')));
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
              ('GET', '/programlar/$program/sartlar') => fx('program_sartlar'),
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
              ('GET', '/odeme/taksit-secenekleri') => fx('odeme_taksit_secenekleri'),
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
      // İki tesis + tesise bağlı olmayan yüzme programlarının kartı (sahte programlarda `tesisId` yok).
      expect((pools as Success<PoolCatalog>).data.items.map((p) => p.id == offSitePoolId), [false, false, true]);
      expect(calls.where((c) => c.path == '/programlar').map((c) => c.queryParameters['tesissiz']), [null, true]);
      expect(call('GET', '/tesisler').queryParameters, {'sayfa': 1, 'boyut': 100});
      expect(call('GET', '/programlar').queryParameters['sadeceKayitAcik'], true); // kartlardaki açık hizmet sayısı
      // Etkin projeye bağlı programlar havuz, spor okulu ve tenis listelerinde yok (site de böyle sorar).
      expect(call('GET', '/programlar').queryParameters['projeDisi'], true);
      expect(call('GET', '/programlar').queryParameters.containsKey('sporOkulu'), isFalse);

      calls.clear();
      final items = await s.items('0193a000-0000-7000-8000-000000000001');
      expect(items.dataOrNull?.length, 2); // yalnız yüzme programları (tenis kursu elenir)
      expect(call('GET', '/programlar').queryParameters['tesisId'], '0193a000-0000-7000-8000-000000000001');
      expect(call('GET', '/programlar').queryParameters['projeDisi'], true);

      calls.clear();
      final offSite = await s.items(offSitePoolId);
      expect(offSite.dataOrNull?.length, 2);
      expect(call('GET', '/programlar').queryParameters, {'tesissiz': true, 'projeDisi': true, 'sayfa': 1, 'boyut': 100});

      calls.clear();
      final tennis = await s.tennisProducts();
      expect(tennis.dataOrNull?.map((t) => t.name), ['Serbest Yüzme Seansı', 'Yüzme Kursu 6-9 Yaş', 'Tenis Yetişkin Kursu']);
      expect(call('GET', '/programlar').queryParameters['sporDali'], 'tenis');
      expect(call('GET', '/programlar').queryParameters['projeDisi'], true);
    });

    test('sessions: takvim?tarih=haftanın ilk günü&gun=7 + detay + profil + çocuklar', () async {
      final s = LiveFacilityService(await client());
      final r = await s.sessions(program, from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18));
      final w = (r as Success<SessionWeek>).data;
      expect(call('GET', '/programlar/$program/takvim').queryParameters, {'tarih': '2026-10-12', 'gun': 7});
      expect(w.slots.length, 3);
      expect(w.participants.length, 2);
      expect(w.title, 'Serbest Yüzme Seansı');
    });

    test('takvim: yeri olan ama satılmayan seans (satilabilirMi: false) satışa kapalı; dolu seans dolu kalır', () {
      SessionSlot map(Map<String, Object?> s) => SessionMappers.slot(
        {'tarih': '2026-10-16'},
        {'id': 's', 'baslangicSaati': '18:00', 'bitisSaati': '19:00', 'kontenjan': 4, 'kayitliSayisi': 0, ...s},
      );
      final closed = map({'durum': 'ACIK', 'kalanKontenjan': 4, 'satilabilirMi': false});
      expect((closed.saleClosed, closed.notOnSale, closed.closedBy), (true, true, null));
      expect(map({'durum': 'ACIK', 'kalanKontenjan': 4, 'satilabilirMi': true}).notOnSale, isFalse);
      final full = map({'durum': 'DOLU', 'kalanKontenjan': 0, 'satilabilirMi': false});
      expect((full.isFull, full.notOnSale), (true, false));
    });

    test('sportsCatalog: dört uç birleşir; joinWaitlist canlıda yok', () async {
      final s = LiveFacilityService(await client());
      final c = await s.sportsCatalog();
      expect(c.dataOrNull?.branches.length, 2);
      expect(call('GET', '/programlar').queryParameters['sadeceKayitAcik'], true);
      expect(call('GET', '/programlar').queryParameters['projeDisi'], true);
      // Havuz hizmetleri, takımlar ve kort kiralama Spor Okulları'nda yok (site de böyle sorar).
      expect(call('GET', '/programlar').queryParameters['sporOkulu'], true);
      final w = await s.joinWaitlist(program, sessionId: 'x');
      expect((w as Failure).error, isA<NotFoundException>().having((e) => e.code, 'code', 'live.yok'));
    });

    test('katalog ve tenis: diskteki son yanıt ağa çıkmadan okunur (ekran iskelet yerine bunu çizer)', () async {
      final s = LiveFacilityService(await client());
      expect(s.cachedSportsCatalog(), isNull);
      expect(s.cachedTennisProducts(), isNull);
      await s.sportsCatalog();
      await s.tennisProducts();
      await pumpEventQueue(); // önbelleğe yazma beklenmez
      calls.clear();
      expect(s.cachedSportsCatalog()?.branches.length, 2);
      expect(s.cachedTennisProducts()?.map((t) => t.name), contains('Tenis Yetişkin Kursu'));
      expect(calls, isEmpty);
    });

    test('sepet: yer tut (kendisi → cocukId yok, beyan) → cart rezerv bitişi → sil → onayla+ödeme', () async {
      final s = LiveCartService(await client(), now: () => DateTime(2026, 10, 16, 18));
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
      expect(cart.data.expiresAt, DateTime.utc(2026, 10, 16, 15, 5).toLocal());

      expect(await s.removeItem('01931000-0000-7000-8000-000000000502'), isA<Success<void>>());

      final r = await s.checkout(discountId: null, useCoupon: true, idempotencyKey: 'idem-1');
      final confirm = call('POST', '/rezervasyon/onayla');
      expect(confirm.headers['Idempotency-Key'], 'idem-1');
      // Bekleme listesine yalnız açık onayla düşülür.
      expect(confirm.data, {'beklemeyeDus': false, 'bakiyeKullan': true});
      // Ödeme kart ekranında başlar: burada yalnız hizmet bedeli sorulur (kart yok, odeme/baslat yok).
      expect(call('GET', '/odeme/taksit-secenekleri').queryParameters, {'kayitId': '01932000-0000-7000-8000-000000000601'});
      expect(calls.where((c) => c.path == '/odeme/baslat'), isEmpty);
      expect((r.dataOrNull?.status, r.dataOrNull?.orderId, r.dataOrNull?.amount), (
        CheckoutStatus.pending3ds,
        '01932000-0000-7000-8000-000000000601',
        100,
      ));

      final wallet = await s.coupons();
      expect(wallet.dataOrNull?.balance, 30);
      expect((await s.discounts()).dataOrNull?.length, 2);
    });

    test('onayla: veli eşliğinde iki kayıt ödeme bekliyor → ikisi de kart adımına (ilki orderId, öteki moreOrderIds)', () async {
      final ok = fxMap('rezervasyon_onayla');
      final kalem = LiveJson.maps(ok['kalemler']).single;
      final s = LiveCartService(
        await client(
          overrides: {
            ('POST', '/rezervasyon/onayla'): {
              ...ok,
              'kalemler': [
                kalem,
                {...kalem, 'kalemId': 'veli-kalem', 'kayitId': 'veli-kayit', 'veliKalemi': true, 'eslikGrubuId': 'e1'},
              ],
            },
          },
        ),
      );
      final r = (await s.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k')).dataOrNull!;
      expect((r.status, r.orderId), (CheckoutStatus.pending3ds, '01932000-0000-7000-8000-000000000601'));
      expect(r.moreOrderIds, ['veli-kayit']);
      expect([for (final c in calls) if (c.path == '/odeme/taksit-secenekleri') c.queryParameters['kayitId']], [
        '01932000-0000-7000-8000-000000000601',
        'veli-kayit',
      ]);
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
      );
      final offer = (await s.offers()).dataOrNull!.single;
      expect((offer.id, offer.applicationId, offer.title, offer.place, offer.group), ('t1', 'k1', 'Yüzme Kursu', 'Fethiye Havuzu', ''));
      expect(offer.deadline, DateTime.utc(2026, 12, 2, 8).toLocal());
      expect(await s.respondOffer('t1', accept: true), isA<Success<void>>());
      expect(await s.respondOffer('t1', accept: false), isA<Success<void>>());
      expect([for (final c in calls) if (c.method == 'POST') c.path], ['/bekleme-teklifleri/t1/kabul', '/bekleme-teklifleri/t1/red']);
    });

    test('kupon kodu: kupon/dogrula {kod, tutar, programId, cocukId} önizleme; onaylamada kuponKodu', () async {
      final s = LiveCartService(
        await client(
          overrides: {
            ('POST', '/kupon/dogrula'): {
              'gecerli': true,
              'indirimTutari': 75.0,
              'mesaj': null,
              'artan': 25.0,
              'artanBakiyeyeGecer': true,
            },
          },
        ),
      );
      final check = (await s.verifyCoupon(' GENC75 ', amount: 300, programId: program, childId: child)).dataOrNull!;
      expect((check.valid, check.discount, check.message), (true, 75.0, null));
      expect((check.leftover, check.leftoverToBalance), (25.0, true));
      // Kategori/kurum kuponunun kapsamı programdan çözülür; programsız sunucu "bu içerikte geçerli değil" der.
      expect(call('POST', '/kupon/dogrula').data, {'kod': 'GENC75', 'tutar': 300, 'programId': program, 'cocukId': child});
      await s.verifyCoupon('GENC75', amount: 300, programId: program);
      expect(calls.where((c) => c.path == '/kupon/dogrula').last.data, {'kod': 'GENC75', 'tutar': 300, 'programId': program});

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

      final s = LiveCartService(await client());
      final pc = await s.precheck(programId: program, participantId: child, groupId: 'g1');
      expect(call('GET', '/rezervasyon/on-denetim').queryParameters, {'programId': program, 'cocukId': child, 'grupId': 'g1'});
      expect(pc.dataOrNull?.warnings.single.code, 'kayit.yakin_saat');
      await s.precheck(programId: program, participantId: self);
      expect(calls.where((c) => c.path == '/rezervasyon/on-denetim').last.queryParameters, {'programId': program});
      // SEANS modeli: seçilen seans sorguya eklenir (yoksa sunucu `seans.gerekli` engeli döner).
      await s.precheck(programId: program, participantId: self, sessionId: 'ses');
      expect(calls.where((c) => c.path == '/rezervasyon/on-denetim').last.queryParameters, {'programId': program, 'seansId': 'ses'});
    });

    test('katılım şartları: çocukta cocukId, kendisinde sorgusuz; şart beyanları yer tutmada beyanlar sözlüğüne girer', () async {
      final f = LiveFacilityService(await client());
      final c = (await f.programConditions(program, participantId: child, child: true)).dataOrNull!;
      expect(c.items, hasLength(4));
      expect(call('GET', '/programlar/$program/sartlar').queryParameters, {'cocukId': child});
      await f.programConditions(program, participantId: self);
      expect(calls.where((c) => c.path == '/programlar/$program/sartlar').last.queryParameters, isEmpty);
      final missing = await LiveFacilityService(
        await client(overrides: {('GET', '/programlar/$program/sartlar'): null}),
      ).programConditions(program, participantId: self);
      expect((missing as Failure).error, isA<NotFoundException>());

      final body = CartMappers.holdBody(
        const ApplicationSubmission(programId: program, participantId: child, declarations: {'REFAKATCI', 'SAGLIK_BEYANI'}),
        selfId: self,
      );
      expect(body, {
        'programId': program,
        'cocukId': child,
        'beyanlar': {'REFAKATCI': 'true', 'SAGLIK_BEYANI': 'true'},
      });
    });

    test('yer tutma gövdesi: grup, yanıtlar, onay hash\'leri, beyanlar; boş sözlükler gönderilmez; onayda bekleme onayı', () async {
      final s = LiveCartService(await client(), now: () => DateTime(2026, 10, 16, 18));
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

    test('ödeme servisi: hizmet bedeli, kartlı başlatma (tek çekim) → ara sayfa, durum', () async {
      final s = LivePaymentService(await client());
      expect((await s.summary('k1')).dataOrNull?.amount, 100);
      expect(call('GET', '/odeme/taksit-secenekleri').queryParameters, {'kayitId': 'k1'});

      const card = CardInput(number: '4543600299100712', expiryMonth: 12, expiryYear: 2030, cvv: '123', holder: 'AYŞE YILMAZ');
      final start = (await s.start('k1', card)).dataOrNull!;
      expect((start.kind, start.attemptNo), (PaymentStartKind.bankForm, 'GK2610161500AB12'));
      final sent = call('POST', '/odeme/baslat').data as Map;
      expect((sent['taksitSayisi'], (sent['kart'] as Map)['kartSahibi']), (1, 'AYŞE YILMAZ'));
      expect(sent.containsKey('onayMetniIdler'), isFalse, reason: 'onay istenmediyse gövde eskisi gibi');

      expect((await s.status('01933000-0000-7000-8000-000000000701')).dataOrNull?.status, PaymentStatus.completed);
    });

    test('ödeme onay metinleri: programId ile sorulur; kimliksiz ya da boş metin atılır; kimlikler gövdede gider', () async {
      final s = LivePaymentService(
        await client(
          overrides: {
            ('GET', '/onay-metinleri/odeme'): [
              {'id': 'm1', 'tip': 'ON_BILGILENDIRME', 'surum': 1, 'baslik': ' Ön bilgilendirme ', 'icerik': '<p>Metin</p>', 'yayinTarihi': null},
              {'id': 'm2', 'tip': 'MESAFELI_SOZLESME', 'surum': 2, 'baslik': 'Sözleşme', 'icerik': '<p>Metin 2</p>', 'yayinTarihi': null},
              {'id': 'm3', 'tip': 'MESAFELI_SOZLESME', 'surum': 3, 'baslik': 'Boş', 'icerik': '<p></p>', 'yayinTarihi': null},
              {'id': '', 'tip': 'MESAFELI_SOZLESME', 'surum': 3, 'baslik': 'Kimliksiz', 'icerik': '<p>x</p>', 'yayinTarihi': null},
            ],
          },
        ),
      );
      final list = (await s.consents(const PaymentRequest(registrationId: 'k1', programId: 'p1'))).dataOrNull!;
      expect([for (final c in list) (c.id, c.title, c.body)], [('m1', 'Ön bilgilendirme', '<p>Metin</p>'), ('m2', 'Sözleşme', '<p>Metin 2</p>')]);
      expect(call('GET', '/onay-metinleri/odeme').queryParameters, {'programId': 'p1'});
      expect(calls.where((c) => c.path == '/kayitlarim'), isEmpty);

      await s.start('k1', const CardInput(number: '4543600299100712', expiryMonth: 12, expiryYear: 2030, cvv: '123'), approvals: const PaymentApprovals(consentIds: ['m1', 'm2']));
      expect((call('POST', '/odeme/baslat').data as Map)['onayMetniIdler'], ['m1', 'm2']);
    });

    test('ödeme onay metinleri: program bilinmiyorsa kayıttan bulunur; bulunamazsa genel set sorulmaz', () async {
      final s = LivePaymentService(
        await client(
          overrides: {
            ('GET', '/kayitlarim'): [
              {'id': 'k0', 'programId': 'p0'},
              {'id': 'k1', 'programId': 'p1'},
            ],
            ('GET', '/onay-metinleri/odeme'): <Object?>[],
          },
        ),
      );
      expect((await s.consents(const PaymentRequest(registrationId: 'k1'))).dataOrNull, isEmpty);
      expect(call('GET', '/onay-metinleri/odeme').queryParameters, {'programId': 'p1'});

      calls.clear();
      expect(await s.consents(const PaymentRequest(registrationId: 'yok', programId: '')), isA<Failure<List<PaymentConsent>>>());
      expect(calls.where((c) => c.path == '/onay-metinleri/odeme'), isEmpty);
    });

    test('ödeme onay metinleri: aidatta aidat=true, kimlikler aidat gövdesinde; uç yoksa (404) hata döner', () async {
      const target = DuesTarget(athleteId: 'spr-1', months: ['2026-11-01']);
      final s = LivePaymentService(
        await client(
          overrides: {
            ('GET', '/onay-metinleri/odeme'): <Object?>[],
            ('POST', '/aidatlarim/odeme'): {'basarili': true, 'odemeId': 'o1', 'denemeNo': 'GK9', 'yonlendirme': 'FORM', 'araSayfaKey': 'k'},
          },
        ),
      );
      await s.consents(const PaymentRequest.dues(target, amount: 600));
      expect(call('GET', '/onay-metinleri/odeme').queryParameters, {'aidat': true});
      expect(calls.where((c) => c.path == '/kayitlarim'), isEmpty);
      await s.startDues(target, const CardInput(number: '4543600299100712', expiryMonth: 12, expiryYear: 2030, cvv: '123'), approvals: const PaymentApprovals(consentIds: ['m1']));
      expect((call('POST', '/aidatlarim/odeme').data as Map)['onayMetniIdler'], ['m1']);

      final old = LivePaymentService(await client(overrides: {('GET', '/onay-metinleri/odeme'): null}));
      final r = await old.consents(const PaymentRequest(registrationId: 'k1', programId: 'p1'));
      expect((r as Failure).error, isA<NotFoundException>());
    });

    test('ödeme servisi: başlatma reddi (basarili:false) gerekçesiyle ValidationException', () async {
      final s = LivePaymentService(
        await client(
          overrides: {
            ('POST', '/odeme/baslat'): {'basarili': false, 'hataKodu': 'kayit.rezervasyon_doldu', 'mesaj': ' Ödeme süresi doldu. '},
          },
        ),
      );
      final r = await s.start('k1', const CardInput(number: '4543600299100712', expiryMonth: 12, expiryYear: 2030, cvv: '123'));
      expect(
        (r as Failure).error,
        isA<ValidationException>().having((e) => (e.code, e.serverMessage), 'kod', ('kayit.rezervasyon_doldu', 'Ödeme süresi doldu.')),
      );
    });

    test('aidat ödemesi: sporcu, aylar, dönüş adresi, kart, tek çekim; tutar gönderilmez', () async {
      final s = LivePaymentService(
        await client(
          overrides: {
            ('POST', '/aidatlarim/odeme'): {'basarili': true, 'odemeId': 'o1', 'denemeNo': 'GK9', 'yonlendirme': 'FORM', 'araSayfaKey': 'k'},
          },
        ),
      );
      final r = await s.startDues(
        const DuesTarget(athleteId: 'spr-1', months: ['2026-11-01', '2026-12-01']),
        const CardInput(number: '4543600299100712', expiryMonth: 12, expiryYear: 2030, cvv: '123'),
      );
      expect((r.dataOrNull?.kind, r.dataOrNull?.paymentId, r.dataOrNull?.attemptNo), (PaymentStartKind.bankForm, 'o1', 'GK9'));
      expect(call('POST', '/aidatlarim/odeme').data, {
        'sporcuId': 'spr-1',
        'aylar': ['2026-11-01', '2026-12-01'],
        'redirectUri': ApiConfig.paymentReturnUrl,
        'kart': {'kartNo': '4543600299100712', 'sonKullanmaAy': 12, 'sonKullanmaYil': 2030, 'cvv': '123', 'kartSahibi': null},
        'taksitSayisi': 1,
      });
    });

    test('başvurular: liste süzgeci istemcide, iptal 204, QR üretimi', () async {
      final s = LiveApplicationService(await client());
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

    test('başvurular: "Öde" → hizmet bedeli sorulur, kart ekranına tutarla geçilir (odeme/baslat yok)', () async {
      final s = LiveApplicationService(await client());
      final r = await s.pay('01932000-0000-7000-8000-000000000602');
      expect(call('GET', '/odeme/taksit-secenekleri').queryParameters, {'kayitId': '01932000-0000-7000-8000-000000000602'});
      expect(calls.where((c) => c.path == '/odeme/baslat'), isEmpty);
      expect((r.dataOrNull?.status, r.dataOrNull?.orderId, r.dataOrNull?.amount), (
        CheckoutStatus.pending3ds,
        '01932000-0000-7000-8000-000000000602',
        100,
      ));
    });

    test('başvurular: bakiyeDusumu ödeme ekranına taşınır (sayı ya da metin); yoksa 0', () async {
      for (final (fee, deduction, expected) in [(75, 25, (75, 25)), ('75.50', '24.50', (75.5, 24.5)), (100, null, (100, 0))]) {
        final s = LiveApplicationService(
          await client(
            overrides: {
              ('GET', '/odeme/taksit-secenekleri'): {
                'hizmetBedeli': fee,
                'taksitSunuluyor': false,
                'secenekler': <Object?>[],
                'bakiyeDusumu': ?deduction,
              },
            },
          ),
        );
        final r = (await s.pay('k9')).dataOrNull!;
        expect((r.status, r.amount, r.balanceDeduction), (CheckoutStatus.pending3ds, expected.$1, expected.$2));
      }
    });

    test('başvurular: indirimle ücretsize düşen kayıt kartsız başlatılır ve onaylanır', () async {
      final s = LiveApplicationService(
        await client(
          overrides: {
            ('GET', '/odeme/taksit-secenekleri'): {'hizmetBedeli': 0, 'taksitSunuluyor': false, 'secenekler': <Object?>[]},
            ('POST', '/odeme/baslat'): {'basarili': true, 'odemeGerekmiyor': true, 'uygulananIndirim': 120},
          },
        ),
      );
      final r = await s.pay('k9');
      expect(call('POST', '/odeme/baslat').data, {'kayitId': 'k9', 'redirectUri': ApiConfig.paymentReturnUrl});
      expect(r.dataOrNull?.status, CheckoutStatus.paid);
    });

    test('başvurular: kayıt artık ödeme beklemiyor (taksit-secenekleri 404) → NotFoundException', () async {
      final s = LiveApplicationService(await client(overrides: {('GET', '/odeme/taksit-secenekleri'): null}));
      expect(((await s.pay('k9')) as Failure).error, isA<NotFoundException>());
      expect(calls.where((c) => c.path == '/odeme/baslat'), isEmpty);
    });
  });
}
