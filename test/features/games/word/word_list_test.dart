import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_list.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Büyütmeden önceki havuz (18 Ara 2026 öncesi; git'te da77023'teki word_list.dart), aynı sırayla. Bu sıra bozulursa
/// geçmiş günlerin ve geçiş gününe dek her günün kelimesi değişir.
final _legacy =
    ('BURSA KUBBE ÇARŞI HAMAM KÖPRÜ TÜRBE HİSAR ÇINAR KAYAK KÖFTE KEBAP ŞEKER BAHÇE ORMAN GÖLET CADDE SOKAK ŞEHİR ÇEŞME '
            'YAYLA NEHİR DENİZ ZİRVE BULUT GÜNEŞ SANAT TARİH KİTAP PAZAR FIRIN SİMİT PİLAV AYRAN ÇORBA BÖREK HELVA LOKUM '
            'ÇİÇEK FİDAN VAPUR LİMAN FENER KEMER DUVAR SARAY KONAK HAVUZ TÜNEL METRO DURAK BİLET TAKIM MÜZİK ŞARKI SAHNE '
            'GÖLGE PERDE KUKLA MASAL KUMAŞ KILIÇ DAVUL ZURNA PINAR TARLA İNCİR KİRAZ KAHVE SOFRA YEŞİL KULÜP ÇADIR YOKUŞ '
            'ARMUT')
        .split(' ');

/// Başlangıçtan ([dayNumberOf]) [day]. günün yerel tarihi; eksi günler başlangıçtan öncesi.
DateTime _dateOf(int day) => DateTime(2026, 1, 1 + day);

void main() {
  const words = DailyWordList.answers;
  const legacy = DailyWordList.legacyLength;
  final grownDay = dayNumberOf(DailyWordList.grownOn);

  group('kelime havuzu', () {
    test('en az 440 kelime: eklenenler (N − 74) 1 yıldan uzun sürer', () {
      expect(words.length, greaterThanOrEqualTo(440));
      expect(words.length - legacy, greaterThanOrEqualTo(366));
    });

    test('hepsi 5 Türkçe harf, Türkçe büyük harfle, tekrarsız', () {
      for (final w in words) {
        expect(w.runes.length, WordRules.length, reason: w);
        expect(w.split('').length, WordRules.length, reason: w);
        expect(w.split('').every(isTurkishLetter), isTrue, reason: w);
        expect(trUpper(w), w, reason: '$w Türkçe büyük harfle yazılmalı');
      }
      final seen = <String>{};
      final dupes = [
        for (final w in words)
          if (!seen.add(w)) w,
      ];
      expect(dupes, isEmpty);
    });

    test('ilk 74 kelime ve sırası değişmedi', () {
      expect(_legacy.length, legacy);
      expect(words.take(legacy), _legacy);
    });
  });

  group('geçiş günü', () {
    test('18 Aralık 2026', () {
      expect(dayKeyOf(DailyWordList.grownOn), '2026-12-18');
      expect(_dateOf(grownDay), DailyWordList.grownOn);
    });

    test('geçiş gününden önceki her gün eski 74\'lük döngüyle birebir aynı', () {
      // 2025 başından geçiş gününün bir öncesine dek (başlangıçtan önceki günler dahil).
      for (var day = -365; day < grownDay; day++) {
        expect(dailyAnswer(_dateOf(day)), _legacy[day % legacy], reason: dayKeyOf(_dateOf(day)));
      }
      // Bugün (17 Ara) eski döngünün 54. kelimesi.
      expect(dailyAnswer(DateTime(2026, 12, 17, 23, 59)), 'SAHNE');
    });

    test('geçişten sonra ilk N − 74 gün eklenen kelimeler sırayla gelir, sonra döngü baştan', () {
      for (var i = 0; i < words.length - legacy; i++) {
        expect(dailyAnswer(_dateOf(grownDay + i)), words[legacy + i], reason: dayKeyOf(_dateOf(grownDay + i)));
      }
      expect(dailyAnswer(_dateOf(grownDay + words.length - legacy)), words.first);
    });

    test('hiçbir kelime 365 gün içinde tekrar etmez: geçişten önceki son 74 gün + sonraki 2 yıl', () {
      final lastSeen = <String, int>{};
      var minGap = 1 << 30;
      for (var day = grownDay - legacy; day <= grownDay + 2 * 365; day++) {
        final w = dailyAnswer(_dateOf(day));
        final prev = lastSeen[w];
        if (prev != null && day >= grownDay) {
          final gap = day - prev;
          if (gap < minGap) minGap = gap;
          expect(gap, greaterThanOrEqualTo(365), reason: '$w: ${dayKeyOf(_dateOf(prev))} → ${dayKeyOf(_dateOf(day))}');
        }
        lastSeen[w] = day;
      }
      // 2 yılda en az bir kelime döndü (pencere gerçekten bir döngüyü kapsıyor).
      expect(minGap, lessThan(1 << 30));
    });
  });
}
