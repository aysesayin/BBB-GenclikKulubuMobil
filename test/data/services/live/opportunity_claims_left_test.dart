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

    test('stok boş = sınırsız; nasilKullanilir sunucudan adım olarak gelir', () {
      final d = OpportunityMappers.detail({
        'id': 'f1',
        'stok': null,
        'nasilKullanilir': ['Kasada fırsatı söyle.', 'QR\'ı okut.'],
      });
      expect(d.summary.stockTotal, 0);
      expect(d.summary.stockRatio, 1);
      expect(d.steps, hasLength(2));
    });
  });
}
