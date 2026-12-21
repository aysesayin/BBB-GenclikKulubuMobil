// Erişilebilirlik denetimi — web `panel/site/tests/e2e/erisilebilirlik.spec.ts` (axe, WCAG 2.1 AA) karşılığı.
//
// Ana ekranlar gerçek DI + mock arka uç + gerçek yönlendiriciyle (overflow_harness.dart `setUpAudit`/`AuditApp`),
// açık VE koyu temada çizilir; Flutter'ın yönerge eşleyicileri uygulanır:
//   - androidTapTargetGuideline (48×48 dp), iOSTapTargetGuideline (44×44 pt)  → WCAG 2.5.8 hedef boyutu
//   - labeledTapTargetGuideline (dokunulan her öğenin adı var)               → WCAG 4.1.2 ad/rol
//   - textContrastGuideline (4.5:1; büyük yazı 3:1)                          → WCAG 1.4.3 kontrast
// Varsayılan `flutter test` koşusunda (CI) çalışır; eşikler düşürülmez.
//
// BİLİNEN İHLALLER: [_known] tablosundaki ekran × tema × yönerge birleşimleri testi düşürmez, konsola
// `A11Y_BILINEN` satırıyla yazılır. Tablodaki birleşim artık geçiyorsa test DÜŞER (satırı silin). Yeni ihlal tabloya
// eklenmez, düzeltilir. Tüm ihlallerin ayrıntısı (bilinenler dahil, düşürerek):
//   flutter test test/audit/a11y_guidelines_test.dart --dart-define=A11Y_TUM=true
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

const _all = bool.fromEnvironment('A11Y_TUM');

final _screens = <String, String>{
  'Keşfet': Routes.home,
  'Etkinlikler': Routes.events,
  'Spor okulları': Routes.sportsSchools,
  'SSS': Routes.faq,
  'Fırsatlar': Routes.opportunities,
  'Kartım': Routes.card,
  "BU'AN": Routes.buan,
  'Profil': Routes.profile,
  'Favorilerim': Routes.favorites,
  'Ayarlar': Routes.settings,
  'Etkinlik ayrıntısı': Routes.event('evt-genclik-kampi'),
  'Fırsat ayrıntısı': Routes.opportunity('opp-teleferik'),
};

final _guidelines = <String, AccessibilityGuideline>{
  'android-hedef': androidTapTargetGuideline,
  'ios-hedef': iOSTapTargetGuideline,
  'etiketli-hedef': labeledTapTargetGuideline,
  'kontrast': textContrastGuideline,
};

/// Bilinen ihlaller (ilk ölçüm 2026-12-22): `'<ekran>|<tema>|<yönerge>'` → ihlalin kısa açıklaması. Rapor ve
/// öncelik: docs/MOBIL_E2E.md › Erişilebilirlik. `labeledTapTargetGuideline` hiçbir ekranda ihlal vermedi.
/// "android-hedef" Material'in 48 dp önerisidir (WCAG 2.5.8 AA 24 px ister; uygulama 44 pt ile iOS/2.5.5 düzeyinde).
const _known = <String, String>{
  'Keşfet|açık|android-hedef': 'başlık: Profilim / Bildirimler 44×44, BUAN bakiyesi 95×36 ve hava durumu çipi 51×36 (< 48 dp)',
  'Keşfet|koyu|android-hedef': 'başlık: Profilim / Bildirimler 44×44, BUAN bakiyesi 95×36 ve hava durumu çipi 51×36 (< 48 dp)',
  'Keşfet|açık|ios-hedef': 'başlık: BUAN bakiyesi çipi 95×36 ve hava durumu çipi 51×36 (< 44 pt)',
  'Keşfet|koyu|ios-hedef': 'başlık: BUAN bakiyesi çipi 95×36 ve hava durumu çipi 51×36 (< 44 pt)',
  'Keşfet|açık|kontrast': 'alt sekme çubuğu seçili olmayan etiket ("Fırsatlar", 11 pt) 3,37:1 (< 4,5:1)',
  'Etkinlikler|açık|android-hedef': 'Geri / Takvimi aç / Haritada gör 44×44 (< 48 dp)',
  'Etkinlikler|koyu|android-hedef': 'Geri / Takvimi aç / Haritada gör 44×44 (< 48 dp)',
  'Etkinlikler|açık|kontrast': 'alt sekme çubuğu seçili olmayan etiket 11 pt 3,37:1',
  'Spor okulları|açık|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Spor okulları|koyu|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Spor okulları|açık|kontrast': 'alt sekme çubuğu seçili olmayan etiket 11 pt 3,37:1',
  'SSS|açık|android-hedef': 'Geri 44×44 (< 48 dp)',
  'SSS|koyu|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Fırsatlar|açık|android-hedef': 'kartlardaki favori kalbi 44×44, arama alanı 287×47 (< 48 dp)',
  'Fırsatlar|koyu|android-hedef': 'kartlardaki favori kalbi 44×44, arama alanı 287×47 (< 48 dp)',
  'Kartım|açık|kontrast': '"QR için kartı çevir" ipucu 12 pt: açıkta 2,48:1, koyuda 1,26:1; açıkta ayrıca sekme etiketi 3,37:1',
  'Kartım|koyu|kontrast': '"QR için kartı çevir" ipucu 12 pt: açıkta 2,48:1, koyuda 1,26:1; açıkta ayrıca sekme etiketi 3,37:1',
  "BU'AN|açık|android-hedef": 'Kazan / Pazar / Lig / Rozet bölüm sekmeleri 82–84×40, Geçmiş işlemlerim 74×44 (< 48 dp)',
  "BU'AN|koyu|android-hedef": 'Kazan / Pazar / Lig / Rozet bölüm sekmeleri 82–84×40, Geçmiş işlemlerim 74×44 (< 48 dp)',
  "BU'AN|açık|ios-hedef": 'Kazan / Pazar / Lig / Rozet bölüm sekmeleri yüksekliği 40 (< 44 pt)',
  "BU'AN|koyu|ios-hedef": 'Kazan / Pazar / Lig / Rozet bölüm sekmeleri yüksekliği 40 (< 44 pt)',
  "BU'AN|açık|kontrast": 'alt sekme çubuğu seçili olmayan etiket 11 pt 3,37:1',
  'Profil|açık|android-hedef': 'Ayarlar / Avatarı düzenle / Kullanıcı kodunu kopyala 44×44 (< 48 dp)',
  'Profil|koyu|android-hedef': 'Ayarlar / Avatarı düzenle / Kullanıcı kodunu kopyala 44×44 (< 48 dp)',
  'Profil|açık|kontrast': 'alt sekme çubuğu seçili olmayan etiket 11 pt 3,37:1',
  'Favorilerim|açık|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Favorilerim|koyu|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Ayarlar|açık|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Ayarlar|koyu|android-hedef': 'Geri 44×44 (< 48 dp)',
  'Etkinlik ayrıntısı|açık|android-hedef': 'Geri / Paylaş 44×44 (< 48 dp)',
  'Etkinlik ayrıntısı|koyu|android-hedef': 'Geri / Paylaş 44×44 (< 48 dp)',
  'Etkinlik ayrıntısı|açık|kontrast': '"ve 52 kişi katılıyor" 13 pt 1,27:1 (açık) / 1,11:1 (koyu); alt çubuğun arkasında kalan satır, olası yanlış pozitif — elle doğrulanmalı',
  'Etkinlik ayrıntısı|koyu|kontrast': '"ve 52 kişi katılıyor" 13 pt 1,27:1 (açık) / 1,11:1 (koyu); alt çubuğun arkasında kalan satır, olası yanlış pozitif — elle doğrulanmalı',
  'Fırsat ayrıntısı|açık|android-hedef': 'Geri / Paylaş / Favorilere ekle 44×44 (< 48 dp)',
  'Fırsat ayrıntısı|koyu|android-hedef': 'Geri / Paylaş / Favorilere ekle 44×44 (< 48 dp)',
  'Fırsat ayrıntısı|açık|kontrast': 'Şartlar maddesi ("•" ve metin, 14 pt) 1,35:1 (açık) / 1,49:1 (koyu); alt çubuğun arkasında kalan satır, olası yanlış pozitif — elle doğrulanmalı',
  'Fırsat ayrıntısı|koyu|kontrast': 'Şartlar maddesi ("•" ve metin, 14 pt) 1,35:1 (açık) / 1,49:1 (koyu); alt çubuğun arkasında kalan satır, olası yanlış pozitif — elle doğrulanmalı',
};

void main() {
  setUpAll(() async {
    await setUpAudit();
    // Kartım kartı eğip çevirmeyi ivmeölçerle dinler (sensors_plus); ekran testinde eklenti yok, akış boş kalır.
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/sensors/method'), (_) async => null);
    for (final sensor in const ['accelerometer', 'user_accel', 'gyroscope', 'magnetometer', 'barometer']) {
      messenger.setMockStreamHandler(
        EventChannel('dev.fluttercommunity.plus/sensors/$sensor'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
    }
  });

  for (final theme in const [ThemeMode.light, ThemeMode.dark]) {
    final themeName = theme == ThemeMode.light ? 'açık' : 'koyu';
    for (final screen in _screens.entries) {
      testWidgets('a11y ${screen.key} · $themeName', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(390, 844) * 3
          ..devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final router = createRouter(sl<SessionController>())..go(screen.value);
        await tester.pumpWidget(AuditApp(router, themeMode: theme));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        final failures = <String>[];
        final knownHits = <String>[];
        for (final g in _guidelines.entries) {
          final key = '${screen.key}|$themeName|${g.key}';
          final result = await g.value.evaluate(tester);
          if (result.passed) {
            // Kontrast ölçümü yazı tipinin çizimine bağlı: CI'daki Linux yazı tipleriyle bilinen kontrast ihlali
            // görünmeyebilir (Windows'ta görünür). Bu yüzden "düzelmiş" uyarısı yalnız boyut/etiket yönergelerinde.
            if (_known.containsKey(key) && g.key != 'kontrast') {
              failures.add('$key: bilinen ihlal düzelmiş, _known tablosundan silin');
            }
            continue;
          }
          // ignore: avoid_print
          if (_all) print('A11Y $key\n${result.reason}');
          if (_known.containsKey(key) && !_all) {
            knownHits.add(key);
          } else {
            failures.add('$key\n${result.reason}');
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        await tester.pump(const Duration(seconds: 30));
        semantics.dispose();
        for (final k in knownHits) {
          // ignore: avoid_print
          print('A11Y_BILINEN $k: ${_known[k]}');
        }
        expect(failures, isEmpty, reason: failures.join('\n\n'));
      });
    }
  }
}
