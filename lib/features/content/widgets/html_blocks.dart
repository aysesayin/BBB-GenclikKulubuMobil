/// Sunucuda temizlenmiş içerik HTML'inin (SSS cevabı, haber/sayfa gövdesi) uygulamada çizilen alt kümesi.
/// HTML paketi yok: izinli etiketler bloklara ve satır içi parçalara çevrilir, gerisinin yalnız metni kalır.
/// Betik/stil gövdesi atılır; görsel yalnız `https://` ya da site içi yol ise.
library;

enum HtmlBlockType { paragraph, heading2, heading3, listItem, quote, image }

/// Satır içi parça: metin + biçim; [href] doluysa bağlantı.
class HtmlSpan {
  const HtmlSpan(this.text, {this.bold = false, this.italic = false, this.underline = false, this.href});

  final String text;
  final bool bold, italic, underline;
  final String? href;

  HtmlSpan withText(String value) => HtmlSpan(value, bold: bold, italic: italic, underline: underline, href: href);
}

class HtmlBlock {
  const HtmlBlock(this.type, {this.spans = const [], this.marker, this.depth = 0, this.src, this.alt});

  final HtmlBlockType type;
  final List<HtmlSpan> spans;

  /// Liste öğesinin işareti (`•`, `1.`).
  final String? marker;
  final int depth;

  /// Görsel bloğu.
  final String? src, alt;

  String get plainText => spans.map((s) => s.text).join();
}

abstract final class HtmlBlocks {
  static final _token = RegExp(r'<!--[\s\S]*?-->|<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:[^>"\x27]|"[^"]*"|\x27[^\x27]*\x27)*)/?>');
  static final _skip = RegExp(r'<(script|style|iframe|object|embed|template)\b[\s\S]*?</\1\s*>', caseSensitive: false);
  static final _attr = RegExp(r'([a-zA-Z-]+)\s*=\s*("([^"]*)"|\x27([^\x27]*)\x27|([^\s>]+))');

  static const _blockTags = {'p', 'div', 'section', 'article', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'blockquote', 'tr', 'figure', 'figcaption'};

  /// [html] düz metinse (etiket yok) satırlar paragraf olur.
  static List<HtmlBlock> parse(String html) {
    final source = html.replaceAll(_skip, '');
    if (!source.contains('<')) {
      return [
        for (final line in decode(source).split(RegExp(r'\n\s*\n')))
          if (line.trim().isNotEmpty) HtmlBlock(HtmlBlockType.paragraph, spans: [HtmlSpan(line.trim())]),
      ];
    }
    final out = <HtmlBlock>[];
    var type = HtmlBlockType.paragraph;
    String? marker;
    var spans = <HtmlSpan>[];
    var bold = 0, italic = 0, underline = 0;
    final links = <String?>[];
    final lists = <_ListState>[];

    void flush() {
      final cleaned = _trim(spans);
      if (cleaned.isNotEmpty) out.add(HtmlBlock(type, spans: cleaned, marker: marker, depth: lists.isEmpty ? 0 : lists.length - 1));
      spans = <HtmlSpan>[];
      type = HtmlBlockType.paragraph;
      marker = null;
    }

    void text(String raw) {
      final t = decode(raw.replaceAll(RegExp(r'\s+'), ' '));
      if (t.isEmpty) return;
      final href = links.lastWhere((h) => h != null, orElse: () => null);
      spans.add(HtmlSpan(t, bold: bold > 0, italic: italic > 0, underline: underline > 0, href: href));
    }

    var at = 0;
    for (final m in _token.allMatches(source)) {
      if (m.start > at) text(source.substring(at, m.start));
      at = m.end;
      final tag = m.group(2)?.toLowerCase();
      if (tag == null) continue;
      final closing = m.group(1) == '/';
      switch (tag) {
        case 'br':
          spans.add(const HtmlSpan('\n'));
        case 'b' || 'strong':
          bold += closing ? -1 : 1;
        case 'i' || 'em':
          italic += closing ? -1 : 1;
        case 'u':
          underline += closing ? -1 : 1;
        case 'a':
          if (closing) {
            if (links.isNotEmpty) links.removeLast();
          } else {
            links.add(safeHref(_attrs(m.group(3) ?? '')['href']));
          }
        case 'ul' || 'ol':
          flush();
          if (closing) {
            if (lists.isNotEmpty) lists.removeLast();
          } else {
            lists.add(_ListState(ordered: tag == 'ol'));
          }
        case 'img' when !closing:
          flush();
          final a = _attrs(m.group(3) ?? '');
          final src = safeImage(a['src']);
          if (src != null) out.add(HtmlBlock(HtmlBlockType.image, src: src, alt: decode(a['alt'] ?? '').trim()));
        case final t when _blockTags.contains(t):
          flush();
          if (closing) break;
          type = switch (t) {
            'h1' || 'h2' => HtmlBlockType.heading2,
            'h3' || 'h4' || 'h5' || 'h6' => HtmlBlockType.heading3,
            'blockquote' => HtmlBlockType.quote,
            'li' => HtmlBlockType.listItem,
            _ => HtmlBlockType.paragraph,
          };
          if (t == 'li') marker = lists.isEmpty ? '•' : lists.last.next();
      }
    }
    if (at < source.length) text(source.substring(at));
    flush();
    return out;
  }

  /// Bağlantı yalnız `https://`, site içi yol, `mailto:` ve `tel:`.
  static String? safeHref(String? raw) {
    final v = decode(raw ?? '').trim();
    final lower = v.toLowerCase();
    if (lower.startsWith('https://') || lower.startsWith('mailto:') || lower.startsWith('tel:')) return v;
    if (v.startsWith('/') && !v.startsWith('//')) return v;
    return null;
  }

  static String? safeImage(String? raw) {
    final v = decode(raw ?? '').trim();
    if (v.toLowerCase().startsWith('https://')) return v;
    if (v.startsWith('/') && !v.startsWith('//')) return v;
    return null;
  }

  static Map<String, String> _attrs(String s) => {
    for (final m in _attr.allMatches(s)) m.group(1)!.toLowerCase(): m.group(3) ?? m.group(4) ?? m.group(5) ?? '',
  };

  static List<HtmlSpan> _trim(List<HtmlSpan> spans) {
    final list = [...spans];
    while (list.isNotEmpty && list.first.text.trim().isEmpty) {
      list.removeAt(0);
    }
    while (list.isNotEmpty && list.last.text.trim().isEmpty) {
      list.removeLast();
    }
    if (list.isEmpty) return list;
    list[0] = list.first.withText(list.first.text.trimLeft());
    list[list.length - 1] = list.last.withText(list.last.text.trimRight());
    return list;
  }

  static final _entity = RegExp(r'&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);');
  static const _named = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' ', 'hellip': '…', 'ndash': '–', 'mdash': '—', 'rsquo': '’', 'lsquo': '‘', 'rdquo': '”', 'ldquo': '“', 'laquo': '«', 'raquo': '»', 'copy': '©', 'reg': '®', 'deg': '°', 'euro': '€', 'bull': '•'};

  static String decode(String s) => s.replaceAllMapped(_entity, (m) {
    final e = m.group(1)!;
    if (e.startsWith('#')) {
      final code = e[1] == 'x' || e[1] == 'X' ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
      return code == null || code <= 0 || code > 0x10FFFF ? m.group(0)! : String.fromCharCode(code);
    }
    return _named[e.toLowerCase()] ?? m.group(0)!;
  });
}

class _ListState {
  _ListState({required this.ordered});
  final bool ordered;
  int _n = 0;
  String next() => ordered ? '${++_n}.' : '•';
}
