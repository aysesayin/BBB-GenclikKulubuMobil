import 'package:bbb_genclik_kulubu_app/core/utils/server_time.dart';
import 'package:flutter_test/flutter_test.dart';

/// Türkiye saatinde mi koşuluyor? Saati sabit değerle karşılaştıran testler yalnız burada anlamlıdır (CI: `TZ`).
final _istanbul = DateTime(2026, 12, 31).timeZoneOffset == const Duration(hours: 3);

void main() {
  group('parseAn', () {
    test('Z işaretli an yerel saate çevrilir', () {
      final d = parseAn('2026-12-31T07:00:00Z')!;
      // isUtc denetimi makine UTC'deyken de toLocal() unutulmasını yakalar.
      expect(d.isUtc, isFalse);
      expect(d, DateTime.utc(2026, 12, 31, 7).toLocal());
    });

    test('Türkiye saatinde 07.00Z ekranda 10.00, 21.30Z ertesi gün 00.30', () {
      expect(parseAn('2026-12-31T07:00:00Z'), DateTime(2026, 12, 31, 10));
      expect(parseAn('2026-12-30T21:30:00Z'), DateTime(2026, 12, 31, 0, 30));
    }, skip: _istanbul ? false : 'Saat dilimi Europe/Istanbul değil');

    test('saat dilimi farkı yazılı an aynı ana çevrilir', () {
      for (final s in [
        '2026-12-31T10:00:00+03:00',
        '2026-12-31T10:00:00+0300',
        '2026-12-31T10:00:00+03',
        '2026-12-31T07:00:00.000+00:00',
      ]) {
        final d = parseAn(s)!;
        expect(d.isUtc, isFalse, reason: s);
        expect(d.isAtSameMomentAs(DateTime.utc(2026, 12, 31, 7)), isTrue, reason: s);
      }
    });

    test('işaretsiz an UTC sayılır', () {
      for (final s in ['2026-12-31T07:00:00', '2026-12-31T07:00:00.0000000', ' 2026-12-31 07:00 ']) {
        final d = parseAn(s)!;
        expect(d.isUtc, isFalse, reason: s);
        expect(d.isAtSameMomentAs(DateTime.utc(2026, 12, 31, 7)), isTrue, reason: s);
      }
    });

    test('saatsiz değer gündür, kaymaz', () => expect(parseAn('2026-12-31'), DateTime(2026, 12, 31)));

    test('boş ve geçersiz değer null', () {
      for (final v in <Object?>[null, '', '   ', 'yarın', 'geçersiz bir tarih', '2026-12-31Tsaat', 20261231]) {
        expect(parseAn(v), isNull, reason: '$v');
      }
    });
  });

  group('parseGun', () {
    test('gün kaydırılmaz', () {
      for (final s in ['2026-12-31', '2026-12-31T00:00:00Z', '2026-12-31T23:59:59Z', '2026-12-31T00:00:00+03:00']) {
        final d = parseGun(s)!;
        expect(d, DateTime(2026, 12, 31), reason: s);
        expect(d.isUtc, isFalse, reason: s);
      }
    });

    test('boş ve geçersiz değer null', () {
      for (final v in <Object?>[null, '', '2026-12', 'geçersiz tarih', 20261231]) {
        expect(parseGun(v), isNull, reason: '$v');
      }
    });
  });
}
