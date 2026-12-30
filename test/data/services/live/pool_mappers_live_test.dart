import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/services_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Havuzlar sayfasının canlı eşlemesi: kart (fotoğraf, ilçe, açık hizmet sayısı) ve hizmet satırı alanları.
/// Satırlar canlı `tesisler` / `programlar` yanıtlarının biçiminde (15 Ara 2026), kişisel veri yok.
void main() {
  const gursu = 'f-gursu', kestel = 'f-kestel';

  Map<String, dynamic> tesis(String id, String ad, String adres, {String? medya, List<String> branslar = const ['Yüzme']}) => {
        'id': id,
        'ad': ad,
        'adres': adres,
        'kapak': medya == null ? null : {'medyaId': medya},
        'branslar': branslar,
      };

  Map<String, dynamic> program({
    String tesisId = gursu,
    String kod = 'ACIK',
    String model = 'DONEMLIK',
    String dal = 'yuzme',
    String kategori = 'HAVUZ_BILEN_UYE',
  }) => {
        'id': 'p-$tesisId-$kategori-$kod-$model',
        'ad': 'Gürsu Yüzme Havuzu – Yüzme Bilen Üye – 5. Dönem',
        'tesisId': tesisId,
        'kategoriKodu': kategori,
        'kategoriAdi': 'Yüzme Bilen Üye',
        'sporDaliSlug': dal,
        'kayitModeli': model,
        'donemId': 'd5',
        'donemAdi': '5. Dönem',
        'ustDonemAdi': '2026-2027 Kış Dönemi',
        'baslangicTarihi': '2027-01-26',
        'bitisTarihi': '2027-02-21',
        'minYas': 13,
        'maksYas': null,
        'seansGunleri': [2, 3, 4, 5],
        'dersGunleri': [],
        'seansSaatleri': [
          {'gun': 2, 'baslangic': '20:00:00', 'bitis': '21:00:00'},
          {'gun': 5, 'baslangic': '20:00:00', 'bitis': '21:00:00'},
        ],
        'cinsiyetler': ['KADIN'],
        'kontenjan': 120,
        'kalanKontenjan': 108,
        'ucret': 500,
        'ucretliMi': true,
        'kayitAlinabilirMi': kod == 'ACIK',
        'kayitDurumu': {'kod': kod, 'satisBaslangici': '2026-12-01T10:00:00', 'satisKapanis': '2027-01-25T23:59:00'},
      };

  test('tesis → havuz kartı: adresten ilçe, kapak fotoğrafı, açık yüzme hizmeti sayısı', () {
    final c = FacilityMappers.poolCatalog(
      [
        tesis(gursu, 'Gürsu Yüzme Havuzu', 'Kurtuluş Mah. Spor Cd. No:3, 16580 Gürsu/Bursa', medya: 'm1'),
        tesis(kestel, 'Kestel Yüzme Havuzu', 'Kestel'),
        tesis('f-tenis', 'Merinos Tenis Kortları', 'Osmangazi', branslar: ['Tenis']),
      ],
      acikProgramlar: [
        program(),
        program(kategori: 'HAVUZ_SPOR_OKULU'),
        program(model: 'DAVETLI'), // antrenör seçer → sayılmaz
        program(dal: 'voleybol'), // tesisin başka branşı → sayılmaz
        program(kod: 'HENUZ_BASLAMADI'), // henüz açılmadı → sayılmaz
      ],
    );
    expect(c.items.map((p) => p.name), ['Gürsu Yüzme Havuzu', 'Kestel Yüzme Havuzu']);
    final g = c.items.first, k = c.items.last;
    expect(g.district, 'Gürsu');
    expect(g.imageUrl, endsWith('/medya/m1/icerik?boy=800'));
    expect(g.openCount, 2);
    expect(k.imageUrl, isNull);
    expect(k.openCount, 0);
  });

  test('açık programlar gelmezse kartta sayı yok (null)', () {
    final c = FacilityMappers.poolCatalog([tesis(gursu, 'Gürsu Yüzme Havuzu', 'Gürsu')]);
    expect(c.items.single.openCount, isNull);
  });

  test('program → hizmet satırı: kısa ad, dönem, yaş, günler, saat, kalan yer, kadınlara özel', () {
    final i = FacilityMappers.serviceItem(program(), facilityId: gursu);
    expect(i.displayTitle, 'Yüzme Bilen Üye');
    expect(i.termId, 'd5');
    expect(i.termLabel, '5. Dönem');
    expect(i.termStart, DateTime(2027, 1, 26));
    expect(i.termEnd, DateTime(2027, 2, 21));
    expect((i.minAge, i.maxAge), (13, null));
    expect(i.weekdays, [2, 3, 4, 5]);
    expect(i.startTime, '20:00');
    expect(i.remaining, 108);
    expect(i.genderOnly, 'KADIN');
    expect(i.icon, 'swim');
    expect(i.tile, 4);
    expect(i.registrationOpen, isTrue);
    expect(i.invited, isFalse);
    expect(i.sessionSale, isFalse); // dönemlik → program sayfası
  });

  test('süzgeç alanları (site gibi): cinsiyet türleri, haftalık seans saatleri, dolu', () {
    final i = FacilityMappers.serviceItem({...program(), 'cinsiyetler': ['kadin', 'ERKEK', 'X']});
    expect(i.genders, ['ERKEK', 'KADIN']);
    expect(i.genderOnly, '');
    expect(i.slots, const [WeeklySlot(day: 2, start: '20:00'), WeeklySlot(day: 5, start: '20:00')]);
    expect(i.full, isFalse);
    expect(FacilityMappers.serviceItem({...program(), 'kalanKontenjan': 0}).full, isTrue);
    // Günlük girişte kontenjan seanstadır; kontenjanı olmayan program da dolu sayılmaz.
    expect(FacilityMappers.serviceItem({...program(model: 'SEANS'), 'kalanKontenjan': 0}).full, isFalse);
    expect(FacilityMappers.serviceItem({...program(), 'kontenjan': 0, 'kalanKontenjan': 0}).full, isFalse);
    // Eski yanıt: seans saatleri yoksa ders günleri + başlangıç saati.
    final old = FacilityMappers.serviceItem({
      ...program(),
      'seansSaatleri': null,
      'seansGunleri': null,
      'dersGunleri': [6, 7],
      'baslangicSaati': '09:30:00',
    });
    expect(old.slots, const [WeeklySlot(day: 6, start: '09:30'), WeeklySlot(day: 7, start: '09:30')]);
  });

  test('antrenör seçer, seansla satılan ve henüz açılmayan programlar', () {
    final invited = FacilityMappers.serviceItem(program(model: 'DAVETLI'));
    expect(invited.invited, isTrue);
    expect(invited.registrationOpen, isFalse);
    expect(FacilityMappers.serviceItem(program(model: 'SEANS')).sessionSale, isTrue);
    final soon = FacilityMappers.serviceItem(program(kod: 'HENUZ_BASLAMADI'));
    expect(soon.registrationOpen, isFalse);
    expect(soon.registration?.code, RegistrationCode.notYetOpen);
  });

  test('yüzme süzgeci: slug yoksa havuz kategori kodu', () {
    expect(FacilityMappers.isSwim(program()), isTrue);
    expect(FacilityMappers.isSwim(program(dal: 'voleybol')), isFalse);
    expect(FacilityMappers.isSwim(program(dal: '')), isTrue);
    expect(FacilityMappers.isSwim(program(dal: '', kategori: 'SPOR_OKULU')), isFalse);
  });

  test('havuz hizmetleri sabit sırada: üye, kurs, spor okulu, engelli saati, diğerleri', () {
    final rows = [
      program(kategori: 'HAVUZ_ENGELLI_SAATI'),
      program(kategori: 'HAVUZ_TAKIM', model: 'DAVETLI'),
      program(kategori: 'HAVUZ_SPOR_OKULU'),
      program(),
      program(kategori: 'HAVUZ_BILMEYEN_KURS'),
    ];
    expect(FacilityMappers.poolOrder(rows).map((j) => j['kategoriKodu']), [
      'HAVUZ_BILEN_UYE',
      'HAVUZ_BILMEYEN_KURS',
      'HAVUZ_SPOR_OKULU',
      'HAVUZ_ENGELLI_SAATI',
      'HAVUZ_TAKIM',
    ]);
  });

  test('tesissiz yüzme programı sonda ayrı kartta; satırda yeri yazar, tesisli ve etkinlik satırı girmez', () {
    Map<String, dynamic> tesissiz(String id, {String kod = 'ACIK', String dal = 'yuzme', String? tip}) => {
          ...program(kod: kod, dal: dal),
          'id': id,
          'tesisId': null,
          'tesisAdi': null,
          'yer': 'Mudanya Sahili',
          'kategoriTipi': ?tip,
        };
    final rows = [
      tesissiz('acik-su'),
      tesissiz('kapali', kod: 'SATIS_BITTI'),
      tesissiz('kosu', dal: 'atletizm'),
      tesissiz('senlik', tip: 'ETKINLIK'),
      program(), // eski sunucu `tesissiz` süzgecini bilmez, tesisli satır da döner
    ];
    expect(FacilityMappers.offSiteSwim(rows).map((j) => j['id']), ['acik-su', 'kapali']);

    final c = FacilityMappers.poolCatalog(
      [tesis(gursu, 'Gürsu Yüzme Havuzu', 'Gürsu')],
      acikProgramlar: const [],
      tesissizProgramlar: rows,
    );
    expect(c.items.map((p) => p.id), [gursu, offSitePoolId]);
    expect(c.items.last.openCount, 1);
    expect(FacilityMappers.poolCatalog([tesis(gursu, 'Gürsu Yüzme Havuzu', 'Gürsu')], tesissizProgramlar: [program()]).items, hasLength(1));

    expect(FacilityMappers.serviceItem(rows.first).place, 'Mudanya Sahili');
    expect(FacilityMappers.serviceItem({...program(), 'tesisAdi': 'Gürsu Yüzme Havuzu', 'yer': null}).place, isEmpty);
  });

  test('örnek veri (mock) satırında durum yoksa kayıt açık sayılır', () {
    expect(const ServiceItem(id: 'x', title: 'Günlük Giriş').registrationOpen, isTrue);
  });
}
