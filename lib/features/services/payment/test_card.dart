import 'package:flutter/foundation.dart';

/// Vakıfbank sanal POS test ortamının bir kartı (gerçek kart değil).
typedef TestCardEntry = ({String number, String expiry, String cvv});

/// Vakıfbank sanal POS test ortamının kartları (gerçek kart değil; bankanın yayımladığı test kartları, 3D Secure
/// şifresi hepsinde aynı). Canlıdaki POS tanımları "Test ortamı"ndayken bu kartlarla ödeme denenir; POS canlıya
/// alınınca banka bu kartları reddeder. 4938…5591 bazen yarım 3D ile reddedilir: o zaman sıradaki kart denenir (ret
/// nedeni web panel › Ödemeler'de).
///
/// Ödeme ekranında yalnız release dışı sürümde ya da `--dart-define=TEST_CARD=true` ile derlenmiş sürümde görünür.
abstract final class TestCard {
  static const enabled = !kReleaseMode || bool.fromEnvironment('TEST_CARD');

  /// "Kartı doldur" bu sırayla doldurur; sonuncudan sonra başa döner ([next]).
  static const List<TestCardEntry> cards = [
    (number: '4938 4101 5770 5591', expiry: '12/29', cvv: '453'),
    (number: '5421 1901 2209 0656', expiry: '04/28', cvv: '916'),
    (number: '5421 1901 2294 4522', expiry: '04/28', cvv: '466'),
    (number: '5521 0101 4082 9928', expiry: '12/29', cvv: '691'),
    (number: '4938 4101 0906 8353', expiry: '12/29', cvv: '503'),
    (number: '6501 7001 2215 3568', expiry: '11/28', cvv: '488'),
  ];

  /// Kart üzerindeki ad alanına yazılan test adı.
  static const holder = 'TEST KULLANICI';

  static const otp = '123456';

  /// [index]'teki karttan sonraki kartın sırası (null → henüz doldurulmadı → ilk kart); sonuncudan sonra 0.
  static int next(int? index) => index == null ? 0 : (index + 1) % cards.length;
}
