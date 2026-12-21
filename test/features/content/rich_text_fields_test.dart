// Backend 0.44.0 (2026-12-21 "kirici"): onay metni `icerik`, fırsat/tesis `aciklama`, branş `tanitim` düz metinden
// temizlenmiş HTML'e geçti; eski düz kayıt `<p>`/`<br>` ile gelir. Alanlar ham taşınır ve `SafeHtmlText` ile çizilir;
// düz önizleme ve "boş mu" denetimi tek yardımcıdan (`HtmlText`). Sayfa/haber gövdesinde görsel ve tablo; banner
// `gorunum`'u (BILGI | UYARI | TEST, bilinmeyen BILGI).
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/html_text.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_consent_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/child_link_mapper.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/opportunity_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/place_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/site_content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/home_site_banners.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/html_blocks.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/safe_html_text.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/widgets/detail_accordion.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements ContentRepository {}

const _old = '<p>Eski düz kayıt &amp; ikinci<br>satır.</p><p>Son paragraf.</p>';
const _rich = '<h2>Başlık</h2><p><strong>Kalın</strong> ve <a href="https://bursa.bel.tr">bağlantı</a>.</p>'
    '<ul><li>Bir</li><li>İki</li></ul>';

Future<void> _pump(WidgetTester tester, Widget child, {double width = 360}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
    ),
  );
  await tester.pump();
}

void main() {
  group('HtmlText (tek düz metin yardımcısı)', () {
    test('etiketler atılır, blok sonları satır, varlıklar bir kez çözülür', () {
      expect(HtmlText.plain(_old), 'Eski düz kayıt & ikinci satır. Son paragraf.');
      expect(HtmlText.plain(_old, keepLines: true), 'Eski düz kayıt & ikinci\nsatır.\nSon paragraf.');
      expect(HtmlText.plain(_rich), 'Başlık Kalın ve bağlantı. Bir İki');
      expect(HtmlText.plain('<table><tr><th>Gün</th><td>Salı</td></tr></table>'), 'Gün Salı');
      expect(HtmlText.plain('<p>a</p><script>alert(1)</script><!-- not -->'), 'a');
    });

    test('iki kez açılmaz; etiketsiz eski metin olduğu gibi kalır', () {
      expect(HtmlText.plain('<p>&amp;lt;b&amp;gt;</p>'), '&lt;b&gt;');
      expect(HtmlText.plain('Ali &amp; Veli'), 'Ali &amp; Veli');
      expect(HtmlText.plain('  satır 1\n\n satır 2 '), 'satır 1 satır 2');
    });

    test('boş gövde: <p></p>, &nbsp; ve yalnız boşluk içerik sayılmaz; görsel sayılır', () {
      for (final v in [null, '', '  ', '<p></p>', '<p>&nbsp;</p>', '<p><br></p>']) {
        expect(HtmlText.hasContent(v), isFalse, reason: '$v');
        expect(HtmlText.orNull(v), isNull, reason: '$v');
      }
      expect(HtmlText.hasContent('<figure><img src="/api/v1/medya/1/icerik" alt="Afiş"></figure>'), isTrue);
      expect(HtmlText.orNull(' <p>x</p> '), '<p>x</p>');
    });

    test('önizleme sözcük sınırında kısalır', () {
      expect(HtmlText.preview('<p>bir iki üç dört beş</p>', maxChars: 12), 'bir iki üç…');
      expect(HtmlText.preview('<p>kısa</p>'), 'kısa');
    });
  });

  group('HtmlBlocks tablo', () {
    test('thead/tbody satırları, th başlık, caption önce paragraf, iç içe tablo açılır, hücre bağlantısı', () {
      final b = HtmlBlocks.parse(
        '<p>Önce</p><table><caption>Program</caption><thead><tr><th>Gün</th><th>Saat</th></tr></thead>'
        '<tbody><tr><td><p>Salı</p></td><td><a href="/tesisler/x">17:00</a></td></tr>'
        '<tr><td><table><tr><td>iç</td><td>tablo</td></tr></table></td></tr>'
        '<tr><td> </td></tr></tbody></table><p>Sonra</p>',
      );
      expect(b.map((e) => e.type), [HtmlBlockType.paragraph, HtmlBlockType.paragraph, HtmlBlockType.table, HtmlBlockType.paragraph]);
      expect(b[1].plainText, 'Program');
      final t = b[2];
      expect(t.columns, 2);
      expect(t.rows.length, 3); // boş satır atılır
      expect(t.rows.first.map((c) => (c.plainText, c.header)), [('Gün', true), ('Saat', true)]);
      expect(t.rows[1].map((c) => c.plainText), ['Salı', '17:00']);
      expect(t.rows[1][1].spans.single.href, '/tesisler/x');
      expect(t.rows[2].single.plainText, 'iç tablo');
      expect(b.last.plainText, 'Sonra');
    });
  });

  group('SafeHtmlText', () {
    testWidgets('eski <p>/<br> kaydı ve zengin değer etiketsiz çizilir', (tester) async {
      await _pump(tester, const Column(children: [SafeHtmlText(_old), SafeHtmlText(_rich)]));
      expect(find.textContaining('<'), findsNothing);
      expect(find.textContaining('&amp;'), findsNothing);
      expect(find.text('Eski düz kayıt & ikinci\nsatır.'), findsOneWidget);
      expect(find.text('Başlık'), findsOneWidget);
      expect(find.textContaining('Kalın ve bağlantı'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('360 px: 5 sütunlu tablo yatay kaydırılır, sayfa taşmaz; 2 sütun genişliğe sığar', (tester) async {
      const wide = '<table><tr><th>A</th><th>B</th><th>C</th><th>D</th><th>E</th></tr>'
          '<tr><td>uzun bir hücre metni burada</td><td>2</td><td>3</td><td>4</td><td>5</td></tr></table>';
      await _pump(tester, const SafeHtmlText(wide));
      expect(tester.takeException(), isNull);
      final scroll = find.descendant(of: find.byType(SafeHtmlText), matching: find.byType(SingleChildScrollView));
      expect(scroll, findsOneWidget);
      expect(tester.getSize(find.byType(Table)).width, 5 * SafeHtmlText.minColumnWidth);
      expect(find.bySemanticsLabel('Tablo (yatay kaydırılabilir)'), findsOneWidget);

      await _pump(tester, const SafeHtmlText('<table><tr><td>Gün</td><td>Salı</td></tr></table>'));
      expect(find.descendant(of: find.byType(SafeHtmlText), matching: find.byType(SingleChildScrollView)), findsNothing);
      expect(tester.getSize(find.byType(Table)).width, 320);
      expect(tester.takeException(), isNull);
    });

    testWidgets('görsel tek medya kuralından: site içi yol API kökünde, http atılır', (tester) async {
      await _pump(
        tester,
        const SafeHtmlText('<p>a</p><img src="http://x/y.png" alt="kötü"><figure><img src="/api/v1/medya/m1/icerik" alt="Afiş"></figure>'),
      );
      final images = tester.widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage)).map((i) => i.imageUrl).toList();
      expect(images, [OpportunityMappers.mediaUrl('/api/v1/medya/m1/icerik')]);
      expect(images.single, startsWith('https://'));
      expect(Uri.parse(images.single).path, '/api/v1/medya/m1/icerik');
      expect(Uri.parse(images.single).host, Uri.parse(ApiConfig.liveBaseUrl).host);
    });
  });

  group('mapper: alan ham HTML taşınır, görünür metinsiz gövde boş', () {
    test('onay metni (profil/onaylar)', () {
      String? content(Object? v) => LiveConsentService.status({'tip': 'KVKK', 'metinId': 'm', 'icerik': v}).content;
      expect(content(_old), _old);
      expect(content(_rich), _rich);
      expect(content('<p></p>'), isNull);
    });

    test('çocuk profili aydınlatma metni (onay-metinleri/cocuk-profili)', () {
      expect(ChildLinkMapper.consentText(const {'id': 'c', 'surum': 1, 'icerik': _rich}).body, _rich);
      expect(ChildLinkMapper.consentText(const {'id': 'c', 'surum': 1, 'icerik': _old}).body, _old);
      expect(() => ChildLinkMapper.consentText(const {'id': 'c', 'icerik': '<p>&nbsp;</p>'}), throwsFormatException);
    });

    test('fırsat ve tesis açıklaması', () {
      expect(OpportunityMappers.detail(const {'id': 'o', 'baslik': 'F', 'aciklama': _rich}).description, _rich);
      expect(OpportunityMappers.detail(const {'id': 'o', 'baslik': 'F', 'aciklama': _old}).description, _old);
      expect(OpportunityMappers.detail(const {'id': 'o', 'baslik': 'F', 'aciklama': '<p></p>'}).description, isNull);
      expect(PlaceMappers.detail(const {'id': 't', 'slug': 't', 'ad': 'Tesis', 'aciklama': _rich}).description, _rich);
      expect(PlaceMappers.detail(const {'id': 't', 'slug': 't', 'ad': 'Tesis', 'aciklama': '<p> </p>'}).description, '');
    });
  });

  testWidgets('fırsat akordeonu: açıklama biçimli gövde (madde imi ve etiket yok)', (tester) async {
    await _pump(
      tester,
      DetailAccordion(sections: const [DetailSection.html('Açıklama', _rich), DetailSection('Şartlar', ['Kimlik'])], expanded: 0, onToggle: (_) {}),
    );
    expect(find.textContaining('Kalın ve bağlantı'), findsOneWidget);
    expect(find.textContaining('<'), findsNothing);
    // Yalnız HTML listesinin iki maddesi: açıklama gövdesi madde imiyle sarılmaz, Şartlar kapalı.
    expect(find.text('•'), findsNWidgets(2));
    expect(find.text('Kimlik'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('banner gorunum', () {
    Map<String, dynamic> strip(Object? look, {String tur = 'UST_SERIT'}) =>
        {'bannerId': 'b', 'tur': tur, 'gorunum': look, 'metin': 'Duyuru metni', 'gorsel': '/api/v1/medya/1/icerik', 'kapatilabilirMi': true};

    test('BILGI · UYARI · TEST; bilinmeyen/boş BILGI; görsel bannerda hep BILGI', () {
      SiteBannerLook? look(Object? v, {String tur = 'UST_SERIT'}) => SiteContentMappers.banner(strip(v, tur: tur))?.look;
      expect(look('BILGI'), SiteBannerLook.info);
      expect(look('UYARI'), SiteBannerLook.warning);
      expect(look('TEST'), SiteBannerLook.test);
      expect(look('uyari'), SiteBannerLook.warning);
      expect(look('YENI_GORUNUM'), SiteBannerLook.info);
      expect(look(null), SiteBannerLook.info);
      expect(look('UYARI', tur: 'GORSEL'), SiteBannerLook.info);
    });

    for (final (look, label, live) in [
      (SiteBannerLook.info, 'Duyuru', false),
      (SiteBannerLook.warning, 'Uyarı', true),
      (SiteBannerLook.test, 'Test aşaması', false),
    ]) {
      testWidgets('şerit ${look.code}: kendi rengi + simge, simgenin adı "$label"${live ? ', canlı bölge' : ''}', (tester) async {
        final repo = _Repo();
        when(repo.banners).thenAnswer((_) async => Success([SiteBanner(id: 'b', kind: SiteBannerKind.strip, look: look, text: 'Metin')]));
        sl.allowReassignment = true;
        sl.registerSingleton<ContentRepository>(repo);
        addTearDown(sl.reset);
        final handle = tester.ensureSemantics();
        await _pump(tester, const HomeSiteBanners());
        await tester.pump();
        final material = tester.widget<Material>(find.byKey(ValueKey('banner-strip-${look.code}')));
        const p = AppPalette.light;
        expect(material.color, switch (look) {
          SiteBannerLook.info => p.primary,
          SiteBannerLook.warning => p.warningSoft,
          SiteBannerLook.test => p.secondary,
        });
        expect(find.bySemanticsLabel(label), findsOneWidget);
        expect(tester.getSemantics(find.text('Metin')), containsSemantics(isLiveRegion: live));
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });
}
