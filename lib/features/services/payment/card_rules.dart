import 'package:flutter/services.dart';

/// Kart formunun istemci doğrulaması (sitenin `shared/odeme/kart.ts`'i ile aynı kurallar). Sunucu aynısını yeniden
/// uygular (`kart.numara_gecersiz`, `kart.son_kullanma_gecersiz`, `kart.cvv_gecersiz`, `kart.sahibi_gecersiz`);
/// buradaki denetim yalnız erken geri bildirimdir. Fonksiyonlar değer döndürür, hiçbir yere yazmaz.
abstract final class CardRules {
  /// ISO/IEC 7812: en çok 19 hane.
  static const maxDigits = 19;

  /// Kart üzerindeki ad en çok 60 karakter.
  static const maxHolder = 60;

  static String digits(String text) => text.replaceAll(RegExp(r'\D'), '');

  /// "4543600000000006" → "4543 6000 0000 0006" (gönderimde boşluk yok).
  static String group(String digits) {
    final d = digits.length > maxDigits ? digits.substring(0, maxDigits) : digits;
    return d.replaceAllMapped(RegExp(r'(\d{4})(?=\d)'), (m) => '${m[1]} ');
  }

  /// Luhn (mod 10); 12–19 hane.
  static bool luhn(String digits) {
    if (!RegExp(r'^\d{12,19}$').hasMatch(digits)) return false;
    var sum = 0;
    var twice = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var d = digits.codeUnitAt(i) - 48;
      if (twice) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
      twice = !twice;
    }
    return sum % 10 == 0;
  }

  /// American Express (34/37) 4, diğerleri 3 hane.
  static int cvvLength(String cardDigits) => RegExp(r'^3[47]').hasMatch(cardDigits) ? 4 : 3;

  static bool cvvValid(String cvv, String cardDigits) => cvv.length == cvvLength(cardDigits) && RegExp(r'^\d+$').hasMatch(cvv);

  /// İki haneli yıl 2000'li yıllar sayılır (sunucuyla aynı).
  static int? fullYear(String year) {
    if (!RegExp(r'^(\d{2}|\d{4})$').hasMatch(year)) return null;
    final y = int.parse(year);
    return year.length == 2 ? 2000 + y : y;
  }

  /// Son kullanma: ay 1–12, yıl bu yıldan 20 yıl sonrasına kadar; kart ayın sonuna kadar geçerli (yerel tarih).
  static bool expiryValid(String month, String year, DateTime now) {
    if (!RegExp(r'^\d{1,2}$').hasMatch(month)) return false;
    final m = int.parse(month);
    final y = fullYear(year);
    if (y == null || m < 1 || m > 12) return false;
    if (y < now.year || y > now.year + 20) return false;
    return y > now.year || m >= now.month;
  }
}

/// Kart numarası alanı: yalnız rakam, dörtlü gruplar, en çok 19 hane.
class CardNumberFormatter extends TextInputFormatter {
  const CardNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = CardRules.group(CardRules.digits(newValue.text));
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Son kullanma alanı: "AA/YY" (yalnız rakam, en çok 4 hane; ikinci haneden sonra eğik çizgi).
class CardExpiryFormatter extends TextInputFormatter {
  const CardExpiryFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = CardRules.digits(newValue.text);
    if (d.length > 4) d = d.substring(0, 4);
    // Silerken eğik çizgide takılmasın: "12/" → geri silince "1".
    final deleting = newValue.text.length < oldValue.text.length;
    final text = d.length > 2 || (d.length == 2 && !deleting) ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
