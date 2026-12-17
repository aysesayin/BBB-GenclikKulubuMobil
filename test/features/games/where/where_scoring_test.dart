import 'package:bbb_genclik_kulubu_app/features/games/where/where_scoring.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/widgets/where_parts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WhereScoring.roundScore', () {
    test('≤250 m tam puan', () {
      expect(WhereScoring.roundScore(0), 1000);
      expect(WhereScoring.roundScore(250), 1000);
    });

    test('250 m–5 km arası doğrusal azalır', () {
      expect(WhereScoring.roundScore(251), 1000); // 999,8 → yuvarlanır
      expect(WhereScoring.roundScore(2625), 500); // tam orta
      expect(WhereScoring.roundScore(1200), 800);
      expect(WhereScoring.roundScore(4999), 0); // 0,2 → yuvarlanır
      var prev = 1001;
      for (var m = 0; m <= 6000; m += 50) {
        final s = WhereScoring.roundScore(m);
        expect(s, lessThanOrEqualTo(prev), reason: '$m m');
        expect(s, inInclusiveRange(0, 1000));
        prev = s;
      }
    });

    test('≥5 km puan yok', () {
      expect(WhereScoring.roundScore(5000), 0);
      expect(WhereScoring.roundScore(80000), 0);
    });
  });

  group('toplam ve başarı', () {
    test('en yüksek toplam tur × 1000', () {
      expect(WhereScoring.maxTotal(3), 3000);
      expect(WhereScoring.maxTotal(0), 0);
    });

    test('varsayılan başarı eşiği en yüksek toplamın yarısı', () {
      expect(WhereScoring.isSuccess(1500, 3), isTrue);
      expect(WhereScoring.isSuccess(1499, 3), isFalse);
      expect(WhereScoring.isSuccess(500, 1), isTrue);
      expect(WhereScoring.isSuccess(0, 0), isFalse, reason: 'tursuz oyun başarı sayılmaz');
    });

    test('panelin yüzdesi: hedef puan yukarı yuvarlanır, sınırda başarı', () {
      expect(WhereScoring.goal(3, 50), 1500);
      expect(WhereScoring.goal(3, 10), 300);
      expect(WhereScoring.goal(3, 100), 3000);
      expect(WhereScoring.goal(3, 67), 2010);
      expect(WhereScoring.goal(0, 50), 0);
      const cases = [(2010, 67, true), (2009, 67, false), (300, 10, true), (299, 10, false), (3000, 100, true), (2999, 100, false)];
      for (final (total, percent, success) in cases) {
        expect(WhereScoring.isSuccess(total, 3, percent: percent), success, reason: '$total / %$percent');
      }
      expect(WhereScoring.isSuccess(0, 0, percent: 10), isFalse);
    });

    test('beyan metni', () {
      expect(WhereScoring.summary(2350), 'Nerede Bu? · 2.350 puan');
      expect(WhereScoring.summary(0), 'Nerede Bu? · 0 puan');
    });
  });

  test('uzaklık metni m / km', () {
    final l = lookupAppLocalizations(const Locale('tr'));
    expect(whereDistanceText(l, 840), '840 m');
    expect(whereDistanceText(l, 2440), '2,4 km');
    expect(whereDistanceText(l, 12600), '13 km');
  });
}
