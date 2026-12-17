import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart' as rules;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });

  group('dayLabelOf', () {
    test('Günün Turu kartıyla aynı biçim: gün ve ay adı, yılsız', () {
      expect(dayLabelOf('2026-12-16', 'tr'), '16 Aralık');
      expect(dayLabelOf('2026-12-16', 'en'), 'December 16');
      expect(dayLabelOf('2027-01-05', 'tr'), '5 Ocak');
      expect(dayLabelOf('2026-12-16', 'tr'), Fmt.dayMonth(DateTime(2026, 12, 16), 'tr'));
    });

    test('boş ya da bozuk anahtar boş metin verir', () {
      expect(dayLabelOf('', 'tr'), '');
      expect(dayLabelOf('16.12.2026', 'tr'), '');
    });
  });

  group('dayKeyOf', () {
    test('ay ve gün iki, yıl dört haneye sıfırla doldurulur', () {
      expect(dayKeyOf(DateTime(2026, 1, 5)), '2026-01-05');
      expect(dayKeyOf(DateTime(2026, 12, 7, 15)), '2026-12-07');
      expect(dayKeyOf(DateTime(987, 3, 4)), '0987-03-04');
    });

    test('günün saati anahtarı değiştirmez', () {
      expect(dayKeyOf(DateTime(2026, 12, 31)), '2026-12-31');
      expect(dayKeyOf(DateTime(2026, 12, 31, 23, 59, 59)), '2026-12-31');
    });
  });

  group('dayNumberOf', () {
    test('başlangıç günü 0, ardışık günler birer artar', () {
      expect(dayNumberOf(DateTime(2026)), 0);
      expect(dayNumberOf(DateTime(2026, 1, 2)), 1);
      expect(dayNumberOf(DateTime(2025, 12, 31)), -1);
      expect(dayNumberOf(DateTime(2026, 12, 16)), 349);
      expect(dayNumberOf(DateTime(2026, 12, 17)) - dayNumberOf(DateTime(2026, 12, 16)), 1);
    });

    test('ay sınırında kayma olmaz', () {
      expect(dayNumberOf(DateTime(2026, 1, 31)), 30);
      expect(dayNumberOf(DateTime(2026, 2)), 31);
      expect(dayNumberOf(DateTime(2026, 2, 28)), 58);
      expect(dayNumberOf(DateTime(2026, 3)), 59);
      expect(dayNumberOf(DateTime(2028, 3)) - dayNumberOf(DateTime(2028, 2, 29)), 1);
      expect(dayNumberOf(DateTime(2028, 2, 29)) - dayNumberOf(DateTime(2028, 2, 28)), 1);
    });

    test('yıl sınırında kayma olmaz', () {
      expect(dayNumberOf(DateTime(2026, 12, 31, 23, 59)), 364);
      expect(dayNumberOf(DateTime(2027)), 365);
      expect(dayNumberOf(DateTime(2028)), 730);
      expect(dayNumberOf(DateTime(2029)), 1096);
    });

    test('günün saati gün sayısını değiştirmez', () {
      expect(dayNumberOf(DateTime(2026, 6, 15, 23, 59, 59)), dayNumberOf(DateTime(2026, 6, 15)));
    });
  });

  group('yaz saati günü (2026-03-29)', () {
    test('gün anahtarı tüm gün aynı', () {
      expect(dayKeyOf(DateTime(2026, 3, 29)), '2026-03-29');
      expect(dayKeyOf(DateTime(2026, 3, 29, 3, 30)), '2026-03-29');
      expect(dayKeyOf(DateTime(2026, 3, 29, 23, 59)), '2026-03-29');
    });

    test('gün sayısı tüm gün aynı, komşu günlerle birer fark', () {
      final n = dayNumberOf(DateTime(2026, 3, 29, 12));
      expect(n, 87);
      expect(dayNumberOf(DateTime(2026, 3, 29)), n);
      expect(dayNumberOf(DateTime(2026, 3, 29, 23, 59, 59)), n);
      expect(dayNumberOf(DateTime(2026, 3, 28, 23, 59)), n - 1);
      expect(dayNumberOf(DateTime(2026, 3, 30)), n + 1);
    });
  });

  test('word_rules aynı yardımcıları dışa verir', () {
    expect(identical(rules.dayKeyOf, dayKeyOf), isTrue);
    expect(identical(rules.dayNumberOf, dayNumberOf), isTrue);
    expect(rules.WordRules.epoch, dayEpoch);
  });
}
