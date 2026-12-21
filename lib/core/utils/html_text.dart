/// Sunucuda temizlenmiş zengin metin (HTML) alanlarının düz metin yardımcıları: onay metni `icerik`, fırsat ve tesis
/// `aciklama`, branş `tanitim` (backend 0.44.0'dan beri HTML; eski düz kayıt `<p>`/`<br>` ile gelir), SSS ve sayfa
/// gövdesi. Ekranda gövde `SafeHtmlText` ile çizilir; kısa önizleme (kart, alt yazı, paylaşım, `maxLines`) ve "panelde
/// gerçekten metin girilmiş mi" denetimi (ortak karar 0048) bu tek yardımcıyla yapılır.
///
/// Etiketsiz metin eski düz metin sayılır ve olduğu gibi döner (varlıkları çözülmez: kaçırılmış metin iki kez
/// açılmaz). HTML'de varlıklar bir kez çözülür, etiketler atılır, blok sonları satır/boşluk olur.
library;

abstract final class HtmlText {
  static final _markup = RegExp(r'</?[a-zA-Z][^<>]*>|<!--');
  static final _skip = RegExp(r'<(script|style|iframe|object|embed|template|svg)\b[\s\S]*?</\1\s*>', caseSensitive: false);
  static final _comment = RegExp(r'<!--[\s\S]*?-->');
  static final _br = RegExp(r'<br\s*/?>', caseSensitive: false);
  static final _cell = RegExp(r'</?(td|th)\b[^>]*>', caseSensitive: false);
  static final _block = RegExp(
    r'</?(p|div|section|article|h[1-6]|li|ul|ol|blockquote|table|thead|tbody|tfoot|tr|figure|figcaption|caption)\b[^>]*>',
    caseSensitive: false,
  );
  static final _tag = RegExp(r'<[^>]*>');
  static final _img = RegExp(r'<img\b', caseSensitive: false);

  /// Metin HTML işaretlemesi taşıyor mu (site `zenginIcerikHtml` ile aynı ölçüt).
  static bool isHtml(String s) => _markup.hasMatch(s);

  /// Görünür düz metin. [keepLines]: paragraf/satır sonları `\n` kalır (çok satırlı önizleme); değilse tek satır.
  static String plain(String? html, {bool keepLines = false}) {
    final source = (html ?? '').trim();
    if (source.isEmpty) return '';
    String text;
    if (isHtml(source)) {
      text = source
          .replaceAll(_skip, '')
          .replaceAll(_comment, '')
          .replaceAll(_br, '\n')
          .replaceAll(_cell, ' ')
          .replaceAll(_block, '\n')
          .replaceAll(_tag, '');
      text = decode(text);
    } else {
      text = source;
    }
    final lines = [
      for (final line in text.replaceAll('\r\n', '\n').split('\n'))
        if (line.replaceAll(RegExp(r'\s+'), ' ').trim() case final t when t.isNotEmpty) t,
    ];
    return lines.join(keepLines ? '\n' : ' ');
  }

  /// [maxChars]'ı aşan önizleme sözcük sınırında kısaltılır, sonuna `…`.
  static String preview(String? html, {int maxChars = 160}) {
    final text = plain(html);
    if (text.length <= maxChars) return text;
    final cut = text.substring(0, maxChars);
    final space = cut.lastIndexOf(' ');
    return '${(space > maxChars * .6 ? cut.substring(0, space) : cut).trimRight()}…';
  }

  /// Gösterilecek içerik var mı: görünür metin ya da görsel. `<p></p>`, `<p>&nbsp;</p>` boş sayılır.
  static bool hasContent(String? html) {
    final s = html ?? '';
    return plain(s).isNotEmpty || (isHtml(s) && _img.hasMatch(s.replaceAll(_skip, '').replaceAll(_comment, '')));
  }

  /// İçerik varsa kırpılmış metin, yoksa null (mapper'larda "panelde girilmedi").
  static String? orNull(Object? v) {
    final s = v is String ? v.trim() : '';
    return hasContent(s) ? s : null;
  }

  static final _entity = RegExp(r'&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);');
  static const _named = {
    'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': '\u00A0', 'hellip': '…', 'ndash': '–',
    'mdash': '—', 'rsquo': '’', 'lsquo': '‘', 'rdquo': '”', 'ldquo': '“', 'laquo': '«', 'raquo': '»', 'copy': '©',
    'reg': '®', 'deg': '°', 'euro': '€', 'bull': '•',
  };

  /// HTML varlıklarını bir kez çözer (`&amp;lt;` → `&lt;`; iki kez açılmaz). Tanınmayan varlık olduğu gibi kalır.
  static String decode(String s) => s.replaceAllMapped(_entity, (m) {
    final e = m.group(1)!;
    if (e.startsWith('#')) {
      final code = e[1] == 'x' || e[1] == 'X' ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
      return code == null || code <= 0 || code > 0x10FFFF ? m.group(0)! : String.fromCharCode(code);
    }
    return _named[e.toLowerCase()] ?? m.group(0)!;
  });
}
