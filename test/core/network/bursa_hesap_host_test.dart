import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Bursa Hesabı alanı ve alt alanları tanınır; benzer adlar tanınmaz', () {
    expect(ApiConfig.isBursaHesap(Uri.parse('https://hesap.bursa.bel.tr/profil')), isTrue);
    expect(ApiConfig.isBursaHesap(Uri.parse('https://test.hesap.bursa.bel.tr/')), isTrue);
    expect(ApiConfig.isBursaHesap(Uri.parse('https://www.bursa.bel.tr/')), isFalse);
    expect(ApiConfig.isBursaHesap(Uri.parse('https://hesap.bursa.bel.tr.ornek.com/')), isFalse);
    expect(ApiConfig.isBursaHesap(Uri.parse('https://sahtehesap.bursa.bel.tr/')), isFalse);
  });
}
