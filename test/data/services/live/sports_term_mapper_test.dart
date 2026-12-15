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
    });
  });
}
