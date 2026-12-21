// Oturumlu profil — web `uye-paneli.spec.ts` / `uye.spec.ts` (Hesabım: ad, menü, alt sayfalar) ve
// `oturum-gecisi.spec.ts` (çıkış oturumu sunucuda da kapatır).
//
// Veri: demo seed'in çocuklu velisi (`…03`, web `VELI_TELEFONU`). Test veri yazmaz; açtığı oturumu çıkışla kapatır.
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_e2e.dart';
import 'support/api.dart';
import 'support/screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('üye: Keşfet → Profil (ad, menü), Başvurularım, Favorilerim, Çıkış sunucu oturumunu kapatır', (tester) async {
    final session = await apiSession(DemoPhones.parent);
    final me = (await apiExpect('profil', session: session, ok: {200})).map;
    final firstName = me['ad'] as String, lastName = me['soyad'] as String;

    await startApp(tester, signIn: E2eSignIn(session));
    // Üye Keşfet'te açılır (karşılama yok); misafir çağrısı çizilmez.
    await expectVisible(tester, find.text('Profil'));
    expect(find.text('Hemen Üye Ol'), findsNothing);
    expect(find.text('Üye olmadan gez'), findsNothing);
    dumpScreen(tester, 'kesfet');

    // Profil sekmesi: ad soyad ve hesap menüsü (veli: Çocuk İşlemleri dahil).
    await tapAndSettle(tester, find.text('Profil').last, settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'profil');
    await expectVisible(tester, find.textContaining(firstName));
    expect(find.textContaining(lastName), findsWidgets);
    expect(find.text('Misafir olarak geziyorsun'), findsNothing);
    for (final item in const ['Başvurularım', 'Favorilerim', 'Çocuk İşlemleri', 'Hesap ayarları']) {
      await scrollTo(tester, find.text(item), reason: 'menü: $item');
    }

    // Alt sayfalar açılır (korumalı; üye karşılamaya düşmez).
    await goTo(tester, Routes.applications, settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'basvurularim');
    expect(currentLocation(tester), startsWith(Routes.applications));
    expect(find.text('Üye olmadan gez'), findsNothing);

    await goTo(tester, Routes.favorites, settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'favorilerim');
    expect(currentLocation(tester), startsWith(Routes.favorites));
    await expectVisible(tester, find.text('Favorilerim'));

    // Çıkış: onay penceresi → karşılama; uygulamanın refresh token'ı sunucuda artık geçersiz.
    await goTo(tester, Routes.profile, settleFor: const Duration(seconds: 3));
    await scrollTo(tester, find.text('Çıkış yap'));
    // Uygulama açılışta jetonu yenilemiş olabilir: sınanan, cihazdaki güncel refresh token'dır.
    final appRefresh = await sl<SecureStorage>().refreshToken;
    expect(appRefresh, isNotNull);
    await tapAndSettle(tester, find.text('Çıkış yap'));
    await expectVisible(tester, find.text('Çıkış yapmak istiyor musun?'));
    dumpScreen(tester, 'cikis-onayi');
    await tapAndSettle(tester, find.text('Çıkış yap').last, settleFor: const Duration(seconds: 4));
    await expectVisible(tester, find.text('Üye olmadan gez'));
    final refreshed = await apiCall('auth/token-yenile', method: 'POST', body: {'refreshToken': appRefresh});
    expect(refreshed.ok, isFalse, reason: 'çıkıştan sonra refresh token reddedilmeli: $refreshed');
  });
}
