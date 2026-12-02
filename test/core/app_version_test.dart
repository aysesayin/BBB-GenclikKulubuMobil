import 'package:bbb_genclik_kulubu_app/core/utils/app_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppVersion', () {
    test('parçalar sayı olarak karşılaştırılır: 1.0.10 > 1.0.9', () {
      expect(AppVersion.compare('1.0.10', '1.0.9'), greaterThan(0));
      expect(AppVersion.compare('1.0.9', '1.0.10'), lessThan(0));
      expect(AppVersion.compare('1.10.0', '1.9.9'), greaterThan(0));
      expect(AppVersion.compare('2.0.0', '1.99.99'), greaterThan(0));
      expect(AppVersion.compare('1.2.3', '1.2.3'), 0);
    });

    test('eksik parça 0: 1.2 == 1.2.0, 1 == 1.0.0', () {
      expect(AppVersion.compare('1.2', '1.2.0'), 0);
      expect(AppVersion.compare('1', '1.0.0'), 0);
      expect(AppVersion.compare('1.2', '1.2.1'), lessThan(0));
    });

    test('sayısal olmayan parça 0; boş → 0.0.0; dördüncü parça yok sayılır', () {
      expect(AppVersion.parse('1.x.3'), [1, 0, 3]);
      expect(AppVersion.parse('abc'), [0, 0, 0]);
      expect(AppVersion.parse(''), [0, 0, 0]);
      expect(AppVersion.parse(' 1.2.3 '), [1, 2, 3]);
      expect(AppVersion.parse('0x10.1.1'), [0, 1, 1]);
      expect(AppVersion.parse('1.2.3.4'), [1, 2, 3]);
    });

    test('derleme numarası / ön sürüm eki yok sayılır', () {
      expect(AppVersion.parse('1.0.3+7'), [1, 0, 3]);
      expect(AppVersion.parse('1.0.3-beta.2'), [1, 0, 3]);
      expect(AppVersion.compare('1.0.0+42', '1.0.0'), 0);
    });

    test('isBelow: yalnız kesin küçükse zorunlu güncelleme', () {
      expect(AppVersion.isBelow('1.0.0', '1.0.1'), isTrue);
      expect(AppVersion.isBelow('1.0.9', '1.0.10'), isTrue);
      expect(AppVersion.isBelow('1.2', '1.2.0'), isFalse);
      expect(AppVersion.isBelow('1.0.1', '1.0.1'), isFalse);
      expect(AppVersion.isBelow('1.1.0', '1.0.9'), isFalse);
      expect(AppVersion.isBelow('1.0.0', ''), isFalse);
    });
  });
}
