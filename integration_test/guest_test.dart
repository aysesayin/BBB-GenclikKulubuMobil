// Misafir gezintisi — web `misafir.spec.ts` (misafir içerik görür, kayıt/korumalı işlem üyelik ister),
// `anasayfa-kurslar.spec.ts` / `etkinlik-takvimi.spec.ts` (ana sayfa, spor okulları, etkinlikler) ve
// `sss-kategorileri.spec.ts` (panelden yönetilen SSS kategorileri; gizli kategori ve sorusu görünmez).
//
// Hazırlık yönetici API'siyle (web ile aynı): görünür + gizli SSS kategorisi, her birinde yayında bir soru. Sonda
// sorular ve kategoriler silinir.
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'app_e2e.dart';
import 'support/api.dart';
import 'support/screen.dart';

final _tag = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
final _visibleName = 'Kamp $_tag';
final _hiddenName = 'Gizli $_tag';
final _visibleQuestion = 'Kampa ne getirmeliyim $_tag?';
final _hiddenQuestion = 'Gizli kategorinin sorusu $_tag?';
const _answer = 'Uyku tulumu ve matara.';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ApiSession admin;
  final categoryIds = <String>[];
  final questionIds = <String>[];

  setUpAll(() async {
    admin = await adminSession();
    Future<String> addCategory(String name) async {
      final r = await apiExpect('yonetim/icerik/sss/kategoriler', session: admin, method: 'POST', body: {'ad': name}, ok: {200});
      categoryIds.add(r.map['kategoriId'] as String);
      return r.map['kod'] as String;
    }

    Future<void> addQuestion(String q, String category) async {
      final r = await apiExpect(
        'yonetim/icerik/sss',
        session: admin,
        method: 'POST',
        body: {'soru': q, 'cevap': '<p>$_answer</p>', 'kategori': category, 'durum': 'YAYINDA', 'siraNo': 0},
        ok: {200},
      );
      questionIds.add(r.map['soruId'] as String);
    }

    final visible = await addCategory(_visibleName);
    final hidden = await addCategory(_hiddenName);
    await addQuestion(_visibleQuestion, visible);
    await addQuestion(_hiddenQuestion, hidden);
    await apiExpect('yonetim/icerik/sss/kategoriler/${categoryIds.last}/gorunurluk', session: admin, method: 'PATCH', body: {'gizli': true}, ok: {200});
  });

  tearDownAll(() async {
    final cleaner = await adminSession();
    final failed = <String>[];
    for (final id in questionIds) {
      final r = await apiCall('yonetim/icerik/sss/$id', session: cleaner, method: 'DELETE');
      if (r.status != 204) failed.add('soru $id: $r');
    }
    for (final id in categoryIds.reversed) {
      final r = await apiCall('yonetim/icerik/sss/kategoriler/$id', session: cleaner, method: 'DELETE');
      if (r.status != 204) failed.add('kategori $id: $r');
    }
    await apiSignOut(cleaner);
    await apiSignOut(admin);
    expect(failed, isEmpty, reason: 'temizlik başarısız');
  });

  testWidgets('misafir: karşılama → Keşfet, spor okulları, etkinlikler; korumalı ekran üyelik ister; SSS kategorileri', (tester) async {
    await startApp(tester);

    // Karşılama: giriş Bursa Hesabı ile; misafir "Üye olmadan gez" ile içeri girer.
    await expectVisible(tester, find.text('Üye olmadan gez'));
    expect(find.text('Giriş yap / Üye ol'), findsOneWidget);
    dumpScreen(tester, 'karsilama');
    await tapAndSettle(tester, find.text('Üye olmadan gez'), settleFor: const Duration(seconds: 4));

    // Keşfet: misafire üyelik çağrısı, kısayollar ve canlı veriden fırsatlar.
    await expectVisible(tester, find.text('Hemen Üye Ol'));
    expect(find.text('Spor Okulları'), findsWidgets);
    dumpScreen(tester, 'kesfet');

    // Spor okulları (kısayoldan): demo dönemi ve branşlar.
    await tapAndSettle(tester, find.text('Spor Okulları'), settleFor: const Duration(seconds: 4));
    await expectVisible(tester, find.textContaining('2026 Kış Dönemi'));
    expect(find.text('Yüzme'), findsWidgets);
    dumpScreen(tester, 'spor-okullari');

    // Etkinlikler: demo etkinliği listede; ayrıntıya girilir.
    await goTo(tester, Routes.events, settleFor: const Duration(seconds: 4));
    await expectVisible(tester, find.text('Kapadokya Kültür Gezisi'));
    await tapAndSettle(tester, find.text('Kapadokya Kültür Gezisi'), settleFor: const Duration(seconds: 4));
    dumpScreen(tester, 'etkinlik-ayrinti');
    await expectVisible(tester, find.text('Kapadokya Kültür Gezisi'));
    expect(find.textContaining('₺'), findsWidgets);

    // Misafirin "Kaydol" / "Başvur"u (sunucunun `kayitEylemi`) üyelik ister: başvuru formu açılmaz, giriş/üyelik yolu
    // gösterilir.
    await tapAndSettle(tester, find.textContaining(RegExp(r'^(Kaydol|Başvur)( · |$)')), settleFor: const Duration(seconds: 3));
    dumpScreen(tester, 'misafir-basvur');
    await expectVisible(tester, find.textContaining('Bursa Hesabı'));
    expect(currentLocation(tester), isNot(startsWith('/basvuru/')));

    // Korumalı ekran (Favorilerim) misafiri karşılamaya döndürür: kayıt/işlem üyelik ister.
    await goTo(tester, Routes.favorites);
    await expectVisible(tester, find.text('Üye olmadan gez'));
    expect(currentLocation(tester), startsWith(Routes.welcome));

    // SSS: panelden eklenen görünür kategori başlığı ve sorusu var; gizli kategori ve sorusu yok.
    await goTo(tester, Routes.faq, settleFor: const Duration(seconds: 4));
    await expectVisible(tester, find.text(_visibleName));
    dumpScreen(tester, 'sss');
    expect(find.text(_hiddenName), findsNothing);
    expect(find.text(_hiddenQuestion), findsNothing);
    await scrollTo(tester, find.text(_visibleQuestion));
    await tapAndSettle(tester, find.text(_visibleQuestion));
    await expectVisible(tester, find.textContaining(_answer));
  });
}
