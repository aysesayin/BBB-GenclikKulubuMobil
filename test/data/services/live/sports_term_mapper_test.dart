import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/services_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SportsMappers.term', () {
    test('üst dönem adı başından atılır; tire / boşluk farkı gözetilmez', () {
      final t = SportsMappers.term({
        'id': 'd5',
        'ad': '2026-2027 Yetişkin Kış Sezonu 5. Dönem',
        'ustDonemAdi': '2026-2027-Yetişkin Kış Sezonu',
        'baslangicTarihi': '2027-01-26',
        'bitisTarihi': '2027-02-21',
      });
      expect(t.label, '5. Dönem');
      expect(t.group, '2026-2027 Yetişkin Kış Sezonu');
      expect(t.start, DateTime(2027, 1, 26));
      expect(t.end, DateTime(2027, 2, 21));
    });

    test('üst dönemle başlamayan ad ve üst dönemsiz kayıt olduğu gibi kalır', () {
      expect(
        SportsMappers.shortTermLabel('1. Dönem Tenis Kortları', '2026-2027 Kış Sezonu Tenis Kortları Dönemleri'),
        '1. Dönem Tenis Kortları',
      );
      expect(SportsMappers.shortTermLabel('2026-2027 Kış Spor Okulları', ''), '2026-2027 Kış Spor Okulları');
      expect(
        SportsMappers.shortTermLabel(
          '2026-2027 Kış Spor Okulları Satranç 3 Aylık Paket (30.01–30.04.2027)',
          '2026-2027 Kış Spor Okulları',
        ),
        'Satranç 3 Aylık Paket (30.01–30.04.2027)',
      );
      final parent = SportsMappers.term({'id': 'u', 'ad': '2026-2027 Kış Spor Okulları', 'ustDonemAdi': null});
      expect((parent.label, parent.group, parent.start), ('2026-2027 Kış Spor Okulları', '', null));
    });

    test('üst dönem adda bölünmüşse başta ve sonda atılır; geriye yalnız "N. Dönem" kalırsa', () {
      // Canlıdaki adlar (22 Ara 2026, hafta içi / hafta sonu dönem yapısı).
      expect(
        SportsMappers.shortTermLabel('2026-2027 Kış Spor Okulları 9. Dönem Hafta Sonu', '2026-2027 Kış Spor Okulları Hafta Sonu'),
        '9. Dönem',
      );
      expect(SportsMappers.shortTermLabel('2026-2027 Kış Spor Okulları 8. Dönem', '2026-2027 Kış Spor Okulları Yüzme'), '8. Dönem');
      expect(
        SportsMappers.term({
          'id': 'y8',
          'ad': '2026-2027 Yetişkin Kış Sezonu 8. Dönem',
          'ustDonemAdi': '2026-2027-Yetişkin Kış Sezonu Hafta İçi',
        }).label,
        '8. Dönem',
      );
      expect(
        SportsMappers.shortTermLabel('2026-2027 Kış Spor Okulları Hafta İçi 9. Dönem', '2026-2027 Kış Spor Okulları Hafta İçi'),
        '9. Dönem',
      );
      // Geriye "N. Dönem" dışında bir şey kalan ad kısaltılmaz.
      expect(
        SportsMappers.shortTermLabel(
          '2026-2027 Kış Spor Okulları Satranç 3 Aylık Paket (30.01–30.04.2027)',
          '2026-2027 Kış Spor Okulları Yüzme',
        ),
        '2026-2027 Kış Spor Okulları Satranç 3 Aylık Paket (30.01–30.04.2027)',
      );
      expect(SportsMappers.shortTermLabel('Kış Dönemi', 'Kış Spor Okulları'), 'Kış Dönemi');
    });

    test('spor okulu (DONEMLIK) programı takvimde açılmaz; tesis, yaş, gün ve saat listede', () {
      final o = SportsMappers.offer({
        'id': 'p1',
        'kalanKontenjan': 72,
        'kayitModeli': 'DONEMLIK',
        'tesisAdi': 'Şahin Başol Spor Kompleksi',
        'minYas': 7,
        'maksYas': 15,
        'dersGunleri': [6, 7],
        'baslangicSaati': '12:00:00',
        'bitisSaati': '15:00:00',
      }, termId: 'd5', ageGroupId: 'a');
      expect(o.sessionSale, isFalse);
      expect((o.facility, o.minAge, o.maxAge, o.start, o.end), ('Şahin Başol Spor Kompleksi', 7, 15, '12:00', '15:00'));
      expect(o.days, [6, 7]);
      expect(SportsMappers.offer({'id': 'k', 'kayitModeli': 'SEANS'}, termId: 't', ageGroupId: 'a').sessionSale, isTrue);
      expect(SportsMappers.offer({'id': 'x'}, termId: 't', ageGroupId: 'a').sessionSale, isFalse, reason: 'alan yok → dönemlik');
    });

    test('program dönemi donemId ile, yoksa donemAdi ile eşlenir', () {
      final c = SportsMappers.catalog(
        sporDallari: [
          {'id': 'b1', 'ad': 'Judo', 'slug': 'judo'},
        ],
        donemler: [
          {'id': 'd5', 'ad': 'Kış 5. Dönem'},
          {'id': 'd6', 'ad': 'Kış 6. Dönem'},
        ],
        kategoriler: const [],
        programlar: [
          {'id': 'p1', 'sporDaliSlug': 'judo', 'donemId': 'd6', 'donemAdi': 'Kış 5. Dönem'},
          {'id': 'p2', 'sporDaliSlug': 'judo', 'donemAdi': 'Kış 5. Dönem'},
        ],
      );
      expect(c.branches.single.offers.map((o) => o.termId), ['d6', 'd5']);
      expect(c.terms.map((t) => t.id), ['d5', 'd6'], reason: 'dönemsiz program yoksa dönemsiz satırı da yok');
    });

    test('dönemsiz program seçicide kendi satırında; tesissizde tesis yerine yeri yazar', () {
      final c = SportsMappers.catalog(
        sporDallari: [
          {'id': 'b1', 'ad': 'Judo', 'slug': 'judo'},
        ],
        donemler: [
          {'id': 'd5', 'ad': 'Kış 5. Dönem'},
        ],
        kategoriler: const [],
        programlar: [
          {'id': 'p1', 'sporDaliSlug': 'judo', 'donemId': 'd5', 'donemAdi': 'Kış 5. Dönem', 'tesisAdi': 'Merinos'},
          {'id': 'p2', 'sporDaliSlug': 'judo', 'donemId': null, 'donemAdi': null, 'tesisAdi': null, 'yer': 'Kültürpark'},
          {'id': 'p3', 'sporDaliSlug': 'bilinmeyen', 'donemId': null},
        ],
      );
      expect(c.terms.map((t) => t.id), ['d5', noTermId]);
      expect(c.branches.single.offers.map((o) => (o.itemId, o.termId, o.facility)), [('p1', 'd5', 'Merinos'), ('p2', noTermId, 'Kültürpark')]);
    });
  });
}
