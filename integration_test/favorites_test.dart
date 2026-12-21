// Fırsat favorisi (FIRSAT) — web `firsat-detay-favori.spec.ts` (üye kalple favoriler, Favorilerim › Fırsatlar'da
// görür) ve `favoriler.spec.ts` (favori aç/kapa sunucuda; temizlik).
//
// Hazırlık yönetici API'siyle (web ile aynı): yeni iş ortağı + YAYINDA fırsat. Üye detayda kalbe basar → sunucuda
// `favorilerim?hedefTipi=FIRSAT` içinde; Favorilerim'de görünür; yeniden basınca çıkar. Sonda üyenin favorileri
// kaldırılır, fırsat DURDURULDU'ya çekilir (web `kapat`).
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_e2e.dart';
import 'support/api.dart';
import 'support/screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ApiSession admin;
  late ApiSession member;
  late String oppId;
  final tag = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final title = 'E2E Mobil Favori $tag';

  Future<Set<String>> favoriteOpportunities() async {
    final r = await apiExpect('favorilerim?hedefTipi=FIRSAT', session: member, ok: {200});
    return {for (final f in r.list) f['hedefId'] as String};
  }

  Future<void> clearFavorites() async {
    final r = await apiExpect('favorilerim', session: member, ok: {200});
    for (final f in r.list) {
      // Uç aç/kapa: listede olan her kayıt bir kez basılınca çıkar.
      await apiExpect('favori', session: member, method: 'POST', body: {'hedefTipi': f['hedefTipi'], 'hedefId': f['hedefId']}, ok: {200});
    }
  }

  setUpAll(() async {
    admin = await adminSession();
    member = await apiSession(DemoPhones.favorites);
    final partner = await apiExpect(
      'yonetim/is-ortaklari',
      session: admin,
      method: 'POST',
      body: {
        'ad': 'E2E Mobil Ortak $tag',
        'webAdresi': 'https://ornek.com.tr',
        'subeler': [
          {'ad': 'Merkez şube', 'adres': 'Atatürk Cd. No:1 Osmangazi', 'calismaSaatleri': '09:00–21:00', 'enlem': 40.1885, 'boylam': 29.061},
        ],
      },
      ok: {201},
    );
    final now = DateTime.now().toUtc();
    final opp = await apiExpect(
      'yonetim/firsatlar',
      session: admin,
      method: 'POST',
      body: {
        'isOrtagiId': partner.body,
        'baslik': title,
        'kategori': 'EGLENCE',
        'indirimEtiketi': '%20',
        'kullanimModeli': 'ORTAK_KOD',
        'ortakKod': 'E2EMOB',
        'baslangicAni': now.subtract(const Duration(hours: 1)).toIso8601String(),
        'bitisAni': now.add(const Duration(days: 10)).toIso8601String(),
        'stok': 5,
        'kisiBasiLimit': 1,
        'kodGecerlilikSaati': 48,
        'siraNo': -1000,
        'aciklama': 'Hafta içi her gün geçerli indirim.',
        'nasilKullanilir': ['Kodu al.', 'Kasada göster.'],
        'kosullar': ['Bir kez yararlanılır.'],
      },
      ok: {201},
    );
    oppId = opp.body! as String;
    await apiExpect('yonetim/firsatlar/$oppId/durum', session: admin, method: 'PATCH', body: {'durum': 'YAYINDA'}, ok: {204});
    await clearFavorites();
  });

  tearDownAll(() async {
    await clearFavorites();
    await apiCall('yonetim/firsatlar/$oppId/durum', session: admin, method: 'PATCH', body: {'durum': 'DURDURULDU'});
    await apiSignOut(admin);
  });

  testWidgets('üye: fırsat detayında kalp → sunucuda FIRSAT favorisi, Favorilerim › Fırsatlar; yeniden basınca çıkar', (tester) async {
    // Kalp düğmesi adını semantics'ten alır (`Favorilere ekle` / `Favorilerden çıkar`); handle test bitmeden kapatılır.
    final semantics = tester.ensureSemantics();
    // Uygulama kendi oturumunu açar (yenileme jetonu uygulamada döner); test API'yi ayrı oturumla okur.
    await startApp(tester, signIn: E2eSignIn(await apiSession(DemoPhones.favorites, deviceName: 'e2e-mobil-uygulama')));

    await goTo(tester, Routes.opportunity(oppId), settleFor: const Duration(seconds: 4));
    await expectVisible(tester, find.text(title));
    dumpScreen(tester, 'firsat-detay');
    final add = find.bySemanticsLabel('Favorilere ekle');
    await expectVisible(tester, add);
    await tapAndSettle(tester, add, settleFor: const Duration(seconds: 3));
    await expectVisible(tester, find.bySemanticsLabel('Favorilerden çıkar'));
    expect(await favoriteOpportunities(), contains(oppId), reason: 'kalp sunucuya yazılmalı');

    // Favorilerim: Fırsatlar grubunda başlığıyla.
    await goTo(tester, Routes.favorites, settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'favorilerim');
    await expectVisible(tester, find.text(title));
    expect(find.textContaining('Fırsat'), findsWidgets);

    // Detayda yeniden kalp: favoriden çıkar (sunucuda da).
    await goTo(tester, Routes.opportunity(oppId), settleFor: const Duration(seconds: 4));
    final remove = find.bySemanticsLabel('Favorilerden çıkar');
    await expectVisible(tester, remove);
    await tapAndSettle(tester, remove, settleFor: const Duration(seconds: 3));
    await expectVisible(tester, find.bySemanticsLabel('Favorilere ekle'));
    expect(await favoriteOpportunities(), isNot(contains(oppId)), reason: 'ikinci basış favoriyi kaldırmalı');
    semantics.dispose();
  });
}
