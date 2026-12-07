import 'package:bbb_genclik_kulubu_app/features/services/payment/card_rules.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _v(String text) => TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));

void main() {
  test('Luhn: 12–19 hane ve sağlama toplamı', () {
    expect(CardRules.luhn('4543600299100712'), isTrue);
    expect(CardRules.luhn('4543600299100713'), isFalse);
    expect(CardRules.luhn('4111111111111111'), isTrue);
    expect(CardRules.luhn('378282246310005'), isTrue);
    expect(CardRules.luhn('4111'), isFalse);
    expect(CardRules.luhn('4111 1111 1111 1111'), isFalse, reason: 'gruplu metin önce rakama indirgenir');
    expect(CardRules.luhn(CardRules.digits('4111 1111 1111 1111')), isTrue);
  });

  test('gruplama: dörtlü, en çok 19 hane', () {
    expect(CardRules.group('4543600299100712'), '4543 6002 9910 0712');
    expect(CardRules.group('45436002991007121234567'), '4543 6002 9910 0712 123');
    expect(CardRules.group('4543'), '4543');
  });

  test('CVV: American Express 4 hane, diğerleri 3; yalnız rakam', () {
    expect(CardRules.cvvLength('378282246310005'), 4);
    expect(CardRules.cvvLength('4111111111111111'), 3);
    expect(CardRules.cvvValid('1234', '378282246310005'), isTrue);
    expect(CardRules.cvvValid('123', '378282246310005'), isFalse);
    expect(CardRules.cvvValid('12a', '4111111111111111'), isFalse);
    expect(CardRules.cvvValid('123', '4111111111111111'), isTrue);
  });

  test('son kullanma: ay sonuna kadar geçerli, en çok 20 yıl ileri, iki haneli yıl 2000+', () {
    final now = DateTime(2026, 12, 5);
    expect(CardRules.fullYear('30'), 2030);
    expect(CardRules.fullYear('2031'), 2031);
    expect(CardRules.fullYear('3'), isNull);
    expect(CardRules.fullYear('203'), isNull);

    expect(CardRules.expiryValid('12', '26', now), isTrue, reason: 'içinde bulunulan ay');
    expect(CardRules.expiryValid('11', '26', now), isFalse);
    expect(CardRules.expiryValid('1', '27', now), isTrue);
    expect(CardRules.expiryValid('13', '27', now), isFalse);
    expect(CardRules.expiryValid('00', '27', now), isFalse);
    expect(CardRules.expiryValid('12', '46', now), isTrue);
    expect(CardRules.expiryValid('01', '47', now), isFalse);
    expect(CardRules.expiryValid('12', '2026', now), isTrue);
    expect(CardRules.expiryValid('', '', now), isFalse);
  });

  test('biçimleyiciler: kart numarası gruplanır; son kullanma AA/YY, silerken eğik çizgide takılmaz', () {
    const number = CardNumberFormatter();
    expect(number.formatEditUpdate(_v(''), _v('4543600299100712')).text, '4543 6002 9910 0712');
    expect(number.formatEditUpdate(_v(''), _v('45-43 abc')).text, '4543');

    const expiry = CardExpiryFormatter();
    expect(expiry.formatEditUpdate(_v(''), _v('1')).text, '1');
    expect(expiry.formatEditUpdate(_v('1'), _v('12')).text, '12/');
    expect(expiry.formatEditUpdate(_v('12/'), _v('12/3')).text, '12/3');
    expect(expiry.formatEditUpdate(_v('12/'), _v('12')).text, '12');
    expect(expiry.formatEditUpdate(_v(''), _v('123456')).text, '12/34');
  });
}
