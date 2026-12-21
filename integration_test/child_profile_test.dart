// Çocuk profili — web `cocuk-profili.spec.ts`: veli bağlama kodu üretir, ikinci oturum kodu `cocuk-oturumu/bagla` ile
// çözer; çocuk oturumunda menü daralır (veliye ait girişler yok), yetişkin ekranına doğrudan gidiş "velin yapabilir"
// ekranına düşer, veli izni kapatınca bölüm kapanır, çıkış velinin PIN'iyle olur.
//
// Veri: demo seed'in çocuk profili velisi (`DemoVerisi.CocukProfili.cs`) — veli `5550009201`, çocuk "Ada". Başta ve
// sonda Ada'nın tüm cihazları kaldırılır, izinler kurum varsayılanına (FIRSAT açık) döner (web `afterAll`).
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_e2e.dart';
import 'support/api.dart';
import 'support/screen.dart';

const _pin = '2580';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ApiSession parent;
  late String childId;
  late String consentId;

  Future<void> removeDevices() async {
    final r = await apiExpect('cocuklar/$childId/oturumlar', session: parent, ok: {200});
    for (final d in r.list) {
      await apiCall('cocuklar/$childId/oturumlar/${d['oturumId']}', session: parent, method: 'DELETE');
    }
  }

  Future<void> setPermissions(Map<String, bool> p) =>
      apiExpect('cocuklar/$childId/erisim', session: parent, method: 'PUT', body: {'izinler': p}, ok: {200});

  /// Veli kodu üretir, kod ikinci (çocuk) oturumla çözülür: web `cocukOturumuKoy`.
  Future<ApiSession> linkChildDevice() async {
    final code = await apiExpect(
      'cocuklar/$childId/baglama-kodu',
      session: parent,
      method: 'POST',
      body: {'veliBeyani': true, 'onayMetniId': consentId},
      ok: {200},
    );
    expect(code.map['kod'] as String, matches(RegExp(r'^\d{6}$')));
    final linked = await apiExpect(
      'cocuk-oturumu/bagla',
      method: 'POST',
      body: {'kod': code.map['kod'], 'baglamaId': code.map['baglamaId'], 'cihazTipi': 'ANDROID', 'cihazAdi': 'e2e-cocuk-mobil'},
      ok: {200},
    );
    return ApiSession.fromTokenJson(linked.map);
  }

  setUpAll(() async {
    parent = await apiSession(DemoPhones.childParent);
    await apiCall('profil/dil', session: parent, method: 'PUT', body: {'dil': 'tr'});
    final children = await apiExpect('profil/cocuklar', session: parent, ok: {200});
    final ada = children.list.where((c) => c['ad'] == 'Ada').toList();
    expect(ada, isNotEmpty, reason: 'demo çocuk "Ada" yok: ${children.body}');
    childId = ada.first['id'] as String;
    consentId = (await apiExpect('onay-metinleri/cocuk-profili', ok: {200})).map['id'] as String;
    await removeDevices();
    await setPermissions({'FIRSAT': true, 'BUAN': true, 'HEDIYE': true});
    await apiExpect('cocuklar/$childId/pin', session: parent, method: 'PUT', body: {'pin': _pin}, ok: {204});
  });

  tearDownAll(() async {
    await removeDevices();
    await setPermissions({'FIRSAT': true});
    await apiSignOut(parent);
  });

  testWidgets('çocuk: kodla bağlı oturum, daralmış profil menüsü, velin yapabilir, izin kapanınca bölüm kapanır', (tester) async {
    final child = await linkChildDevice();
    await startApp(tester, signIn: E2eSignIn(child));
    await expectVisible(tester, find.text('Profil'));
    dumpScreen(tester, 'cocuk-kesfet');
    // İzinli bölüm sekmesi var (FIRSAT açık).
    expect(find.text('Fırsatlar'), findsWidgets);

    // Profil: veliye ait girişler (çocuk işlemleri, kuponlar, indirim tanımla, hesap ayarları değişikliği) yok.
    await tapAndSettle(tester, find.text('Profil').last, settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'cocuk-profil');
    await scrollTo(tester, find.text('Çıkış yap'));
    for (final hidden in const ['Çocuk İşlemleri', 'Kuponlarım', 'İndirim Tanımla']) {
      expect(find.text(hidden), findsNothing, reason: 'çocukta "$hidden" çizilmemeli');
    }

    // Yetişkin ekranına doğrudan gidiş (bağlantı / bildirim) → "Bu işlemi velin yapabilir".
    await goTo(tester, Routes.children, settleFor: const Duration(seconds: 3));
    dumpScreen(tester, 'cocuk-velin-yapabilir');
    await expectVisible(tester, find.text('Bu işlemi velin yapabilir.'));
    expect(currentLocation(tester), startsWith(Routes.childBlocked));
    await goTo(tester, Routes.payment, settleFor: const Duration(seconds: 2));
    await expectVisible(tester, find.text('Bu işlemi velin yapabilir.'));

    // Veli FIRSAT'ı kapatır → sunucu çocuğun fırsat isteğine 403 `cocuk.izin_kapali` verir, erişim yenilenir; fırsatlar
    // ekranı "Bu bölüm velin tarafından kapatıldı" ekranına döner.
    await setPermissions({'FIRSAT': false, 'BUAN': true, 'HEDIYE': true});
    await goTo(tester, Routes.opportunities, settleFor: const Duration(seconds: 5));
    dumpScreen(tester, 'cocuk-izin-kapali');
    await expectVisible(tester, find.text('Bu bölüm velin tarafından kapatıldı.'));
    await setPermissions({'FIRSAT': true, 'BUAN': true, 'HEDIYE': true});
  });

  testWidgets('çocuk: "Çıkış yap" PIN ekranını açar; yanlış PIN hata, doğru PIN cihazda ve sunucuda oturumu kapatır', (tester) async {
    await removeDevices();
    final child = await linkChildDevice();
    await startApp(tester, signIn: E2eSignIn(child));
    await expectVisible(tester, find.text('Profil'));

    // Düz çıkış reddedilir (veli bağladı: 403 `cocuk.cikis_onayi_gerekli`) → PIN ekranı.
    await goTo(tester, Routes.profile, settleFor: const Duration(seconds: 3));
    await scrollTo(tester, find.text('Çıkış yap'));
    await tapAndSettle(tester, find.text('Çıkış yap'), settleFor: const Duration(seconds: 2));
    if (find.text('Çıkış yapmak istiyor musun?').evaluate().isNotEmpty) {
      await tapAndSettle(tester, find.text('Çıkış yap').last, settleFor: const Duration(seconds: 3));
    }
    await expectVisible(tester, find.text('Profilden çık'));
    dumpScreen(tester, 'cocuk-cikis-pin');
    expect(find.text("Velinin PIN'i"), findsWidgets);
    await tester.enterText(find.byType(EditableText).first, '9999');
    await tapAndSettle(tester, find.text('Çıkış yap').last, settleFor: const Duration(seconds: 3));
    await expectVisible(tester, find.textContaining('PIN yanlış'));
    await tester.enterText(find.byType(EditableText).first, _pin);
    await tapAndSettle(tester, find.text('Çıkış yap').last, settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'cocuk-cikis-sonrasi');
    await expectGone(tester, find.text('Profilden çık'));
    expect(await sl<SecureStorage>().refreshToken, isNull, reason: 'PIN ile çıkış cihazdaki oturumu silmeli');
    final devices = await apiExpect('cocuklar/$childId/oturumlar', session: parent, ok: {200});
    expect(devices.list, isEmpty, reason: 'PIN ile çıkış sunucudaki çocuk oturumunu kapatmalı');
  });
}
