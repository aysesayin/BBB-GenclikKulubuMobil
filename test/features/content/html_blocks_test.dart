import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/active_languages.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/html_blocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HtmlBlocks', () {
    test('paragraf, başlık, liste ve satır içi biçim', () {
      final b = HtmlBlocks.parse(
        '<h2>Kayıt</h2><p>Önce <strong>giriş</strong> yap, sonra <em>formu</em> doldur.</p>'
        '<ol><li>Bir</li><li>İki</li></ol><ul><li>Madde</li></ul>',
      );
      expect(b.map((e) => e.type), [
        HtmlBlockType.heading2,
        HtmlBlockType.paragraph,
        HtmlBlockType.listItem,
        HtmlBlockType.listItem,
        HtmlBlockType.listItem,
      ]);
      expect(b[1].plainText, 'Önce giriş yap, sonra formu doldur.');
      expect(b[1].spans.firstWhere((s) => s.text == 'giriş').bold, isTrue);
      expect(b[1].spans.firstWhere((s) => s.text == 'formu').italic, isTrue);
      expect(b.skip(2).map((e) => e.marker), ['1.', '2.', '•']);
    });

    test('bağlantı yalnız güvenli adreslerde; betik ve stil gövdesi atılır', () {
      final b = HtmlBlocks.parse(
        '<p><a href="/sss#soru-3">SSS</a> · <a href="javascript:alert(1)">kötü</a> · <a href="https://bursa.bel.tr">site</a></p>'
        '<script>alert(1)</script><style>p{}</style>',
      );
      final links = b.single.spans.where((s) => s.href != null).map((s) => (s.text, s.href)).toList();
      expect(links, [('SSS', '/sss#soru-3'), ('site', 'https://bursa.bel.tr')]);
      expect(b.single.plainText, isNot(contains('alert')));
    });

    test('varlıklar çözülür, br satır sonu, görsel yalnız https/göreli', () {
      final b = HtmlBlocks.parse('<p>A &amp; B&nbsp;&#8211;&#x20AC;<br>C</p><img src="http://x/y.png"><img src="/api/v1/medya/1/icerik" alt="Afiş">');
      expect(b.first.plainText, 'A & B –€\nC');
      expect(b.where((e) => e.type == HtmlBlockType.image).map((e) => (e.src, e.alt)), [('/api/v1/medya/1/icerik', 'Afiş')]);
    });

    test('etiketsiz düz metin paragraflara bölünür', () {
      final b = HtmlBlocks.parse('Birinci paragraf.\n\nİkinci paragraf.');
      expect(b.map((e) => e.plainText), ['Birinci paragraf.', 'İkinci paragraf.']);
    });
  });

  test('ActiveLanguagesBuilder.offered: etkin ∩ desteklenen; tr ve şu anki dil hep; bilinmiyorsa hepsi', () {
    expect(ActiveLanguagesBuilder.offered({'tr', 'de', 'fr'}, 'tr'), ['tr', 'de']);
    expect(ActiveLanguagesBuilder.offered({'tr', 'en'}, 'tr'), ['tr', 'en']);
    expect(ActiveLanguagesBuilder.offered({'tr'}, 'en'), ['tr', 'en'], reason: 'şu anki dilden geri dönülebilsin');
    expect(ActiveLanguagesBuilder.offered(const {}, 'tr'), LocaleController.supported);
  });
}
