import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/opportunity_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Fırsat detayı: kalan hak', () {
    test('uygunluk.kalanHak önce, yoksa detayın kalanHak alanı', () {
      expect(OpportunityMappers.detail({'id': 'f1', 'kalanHak': 2, 'uygunluk': {'uygunMu': true, 'kalanHak': 1}}).remainingClaims, 1);
      expect(OpportunityMappers.detail({'id': 'f1', 'kalanHak': 2}).remainingClaims, 2);
    });

    test('oturumsuz istekte kalan hak boş', () {
      expect(OpportunityMappers.detail({'id': 'f1', 'kalanHak': null}).remainingClaims, isNull);
    });

    test('stok: tükendi yalnız kalanStok 0; sayı gizli ya da sınırsızsa ikisi de boş', () {
      for (final (json, left, total, soldOut) in [
        ({'stok': 500, 'kalanStok': 120}, 120, 500, false),
        ({'stok': null, 'kalanStok': null}, null, null, false),
        ({'stok': null, 'kalanStok': 0}, 0, null, true),
        ({'stok': 500, 'kalanStok': 0}, 0, 500, true),
        ({'stok': 500, 'kalanStok': null}, null, 500, false),
        // Alanı hiç göndermeyen yanıt: kalan = stok.
        ({'stok': 500}, 500, 500, false),
        (<String, Object?>{}, null, null, false),
      ]) {
        final d = OpportunityMappers.detail({'id': 'f1', ...json});
        expect((d.summary.stockRemaining, d.summary.stockTotal, d.summary.soldOut, d.soldOut), (left, total, soldOut, soldOut), reason: '$json');
      }
    });

    test('stok boş = sınırsız; nasilKullanilir sunucudan adım olarak gelir', () {
      final d = OpportunityMappers.detail({
        'id': 'f1',
        'stok': null,
        'nasilKullanilir': ['Kasada fırsatı söyle.', 'QR\'ı okut.'],
      });
      expect(d.summary.stockTotal, isNull);
      expect(d.summary.stockRatio, isNull);
      expect(d.steps, hasLength(2));
    });
  });
}
