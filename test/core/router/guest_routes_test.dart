import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

/// Misafir başvuru formunu açamaz (katılımcı hesaptan gelir): bağlantıyla doğrudan açılış da karşılamaya gider.
/// Seans takvimi ve program sayfası misafire açık kalır.
void main() {
  test('başvuru formu oturum ister; seans ve etkinlik sayfası istemez', () {
    expect(Routes.apply('p-1'), '/basvuru/p-1');
    expect(Routes.isProtected(Routes.apply('p-1')), isTrue);
    expect(Routes.isProtected(Routes.sessions('p-1')), isFalse);
    expect(Routes.isProtected(Routes.event('p-1')), isFalse);
  });
}
