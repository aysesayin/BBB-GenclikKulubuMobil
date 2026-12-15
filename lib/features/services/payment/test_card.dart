import 'package:flutter/foundation.dart';

/// Vakıfbank sanal POS test ortamının kartı (gerçek kart değil; Vakıfbank/PayFlex test örneklerindeki kart, 3D Secure
/// şifresi bankanın rehberindeki gibi). Canlıdaki POS tanımları "Test ortamı"ndayken bu kartla ödeme denenir; POS canlıya
/// alınınca banka bu kartı reddeder.
///
/// Ödeme ekranında yalnız release dışı sürümde ya da `--dart-define=TEST_CARD=true` ile derlenmiş sürümde görünür.
abstract final class TestCard {
  static const enabled = !kReleaseMode || bool.fromEnvironment('TEST_CARD');

  static const number = '4938 4101 5770 5591';
  static const expiry = '12/29';
  static const cvv = '453';
  static const otp = '123456';
}
