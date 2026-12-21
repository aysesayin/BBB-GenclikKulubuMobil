import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../data/services/live/mappers/opportunity_mappers.dart';
import '../../../l10n/l10n.dart';
import '../content_links.dart';
import 'html_blocks.dart';

/// Temizlenmiş içerik HTML'i (SSS cevabı, haber/sayfa gövdesi, onay metni, fırsat/tesis açıklaması, branş tanıtımı)
/// için güvenli basit gösterim: paragraf, başlık, liste, alıntı, kalın/italik/altı çizili, bağlantı, görsel ve tablo.
/// Bağlantı uygulama ekranına ya da tarayıcıya gider ([openSiteHref]). Görsel adresi tek medya kuralından geçer
/// ([OpportunityMappers.mediaUrl]: yalnız `https://`, site içi yol API kökünde çözülür). Tablo dar ekranda taşmaz:
/// sütunlar sığmazsa yatay kaydırılır (site `.zengin-tablo`).
class SafeHtmlText extends StatefulWidget {
  const SafeHtmlText(this.html, {super.key, this.fontSize = 14, this.color, this.weight = FontWeight.w600});

  /// Tablonun en dar sütunu: 360 px ekranda iki sütun yan yana sığar; daha çok sütun yatay kaydırılır.
  static const minColumnWidth = 128.0;

  final String html;
  final double fontSize;
  final Color? color;
  final FontWeight weight;

  @override
  State<SafeHtmlText> createState() => _SafeHtmlTextState();
}

class _SafeHtmlTextState extends State<SafeHtmlText> {
  late List<HtmlBlock> _blocks;
  final _recognizers = <TapGestureRecognizer>[];

  // Bağlantılar klavyeyle de odaklanır (WCAG 2.1.1): her bağlantıya bir odak düğümü; odaktaki bağlantı vurgulanır.
  final _linkFocus = <FocusNode>[];
  var _linkIndex = 0;
  var _blockLinks = <(FocusNode, String)>[];

  @override
  void initState() {
    super.initState();
    _blocks = HtmlBlocks.parse(widget.html);
  }

  @override
  void didUpdateWidget(SafeHtmlText old) {
    super.didUpdateWidget(old);
    if (old.html != widget.html) _blocks = HtmlBlocks.parse(widget.html);
  }

  @override
  void dispose() {
    _disposeRecognizers();
    for (final n in _linkFocus) {
      n.dispose();
    }
    super.dispose();
  }

  FocusNode _nextLinkFocus() {
    if (_linkIndex == _linkFocus.length) {
      _linkFocus.add(FocusNode(debugLabel: 'html-link')..addListener(_onLinkFocus));
    }
    return _linkFocus[_linkIndex++];
  }

  void _onLinkFocus() {
    if (mounted) setState(() {});
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TextSpan _span(HtmlSpan s, TextStyle base, AppPalette p) {
    var style = base.copyWith(
      fontWeight: s.bold ? FontWeight.w900 : null,
      fontStyle: s.italic ? FontStyle.italic : null,
      decoration: s.underline || s.href != null ? TextDecoration.underline : null,
    );
    final href = s.href;
    if (href == null) return TextSpan(text: s.text, style: style);
    final focus = _nextLinkFocus();
    _blockLinks.add((focus, href));
    final link = focus.hasFocus ? p.teal : p.accentText;
    style = style.copyWith(color: link, fontWeight: FontWeight.w800, decorationColor: link);
    // Klavye odağı görünür (WCAG 2.4.7): açık turkuaz zemin, kalın alt çizgi.
    if (focus.hasFocus) style = style.copyWith(backgroundColor: p.tealS, decorationThickness: 2);
    final r = TapGestureRecognizer()..onTap = () => openSiteHref(context, href);
    _recognizers.add(r);
    final external = href.toLowerCase().startsWith('https://') && !href.startsWith(ApiConfig.liveSiteUrl);
    return TextSpan(
      text: s.text,
      style: style,
      recognizer: r,
      semanticsLabel: external ? context.l10n.icrLinkOpensBrowser(s.text.trim()) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    _linkIndex = 0;
    final p = context.palette;
    final ink = widget.color ?? p.mut;
    final base = AppTypography.body(widget.fontSize, weight: widget.weight, color: ink, height: 1.5);
    final children = <Widget>[];
    for (final b in _blocks) {
      if (children.isNotEmpty) children.add(SizedBox(height: b.type == HtmlBlockType.listItem ? 4 : 10));
      children.add(_block(b, base, p));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
  }

  /// Bağlantılı blokta, metnin altına her bağlantı için görünmez bir odak noktası eklenir: Tab sırayla bağlantılara
  /// gelir, Enter / Boşluk açar. Ekran okuyucu bağlantıları metin içinde (bağlantı olarak) zaten okur.
  Widget _block(HtmlBlock b, TextStyle base, AppPalette p) {
    _blockLinks = [];
    final body = _blockBody(b, base, p);
    if (_blockLinks.isEmpty) return body;
    final links = _blockLinks;
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          body,
          for (final (node, href) in links)
            FocusableActionDetector(
              focusNode: node,
              includeFocusSemantics: false,
              actions: {
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    openSiteHref(context, href);
                    return null;
                  },
                ),
              },
              child: const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  Widget _blockBody(HtmlBlock b, TextStyle base, AppPalette p) {
    TextSpan spans(TextStyle style) => TextSpan(children: [for (final s in b.spans) _span(s, style, p)]);
    switch (b.type) {
      case HtmlBlockType.heading2 || HtmlBlockType.heading3:
        final size = widget.fontSize + (b.type == HtmlBlockType.heading2 ? 5 : 2);
        return Semantics(
          header: true,
          child: Text.rich(spans(AppTypography.body(size, weight: FontWeight.w900, color: p.ink, height: 1.3))),
        );
      case HtmlBlockType.listItem:
        return Padding(
          padding: EdgeInsetsDirectional.only(start: 4 + b.depth * 16.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: SizedBox(width: 22, child: Text(b.marker ?? '•', style: base.copyWith(color: p.ink, fontWeight: FontWeight.w900)))),
              Expanded(child: Text.rich(spans(base))),
            ],
          ),
        );
      case HtmlBlockType.quote:
        return Container(
          padding: const EdgeInsetsDirectional.only(start: 12),
          decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: p.line, width: 3))),
          child: Text.rich(spans(base.copyWith(fontStyle: FontStyle.italic))),
        );
      case HtmlBlockType.table:
        return _table(b, base, p);
      case HtmlBlockType.image:
        final url = OpportunityMappers.mediaUrl(b.src);
        if (url == null) return const SizedBox.shrink();
        final alt = b.alt ?? '';
        final image = ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.tile),
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            memCacheWidth: imageCacheWidth(context),
            errorWidget: (_, _, _) => const SizedBox.shrink(),
          ),
        );
        // alt="" süs görselidir: adsız "görsel" düğümü de kalmaz (WCAG 1.1.1).
        if (alt.isEmpty) return ExcludeSemantics(child: image);
        return Semantics(image: true, label: alt, excludeSemantics: true, child: image);
      case HtmlBlockType.paragraph:
        return Text.rich(spans(base));
    }
  }

  /// Tablo: kenarlıklı ızgara, `th` kalın ve açık zeminli. Sütunlar genişliğe sığarsa paylaşılır, sığmazsa her sütun
  /// [SafeHtmlText.minColumnWidth] olur ve tablo yatay kaydırılır (sayfa taşmaz). Ekran okuyucu bölgeyi "Tablo" diye duyurur.
  Widget _table(HtmlBlock b, TextStyle base, AppPalette p) {
    final columns = b.columns;
    final cellStyle = base.copyWith(height: 1.4);
    final headStyle = cellStyle.copyWith(color: p.ink, fontWeight: FontWeight.w900);
    TableRow row(List<HtmlCell> cells) => TableRow(
      children: [
        for (var i = 0; i < columns; i++)
          if (i < cells.length)
            Container(
              color: cells[i].header ? p.sf2 : null,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Semantics(
                header: cells[i].header,
                child: Text.rich(
                  TextSpan(children: [for (final s in cells[i].spans) _span(s, cells[i].header ? headStyle : cellStyle, p)]),
                ),
              ),
            )
          else
            const SizedBox.shrink(),
      ],
    );
    final rows = [for (final r in b.rows) row(r)];
    final border = TableBorder.all(color: p.line, borderRadius: BorderRadius.circular(AppRadii.sm));
    return Semantics(
      container: true,
      label: context.l10n.icrTableRegion,
      child: LayoutBuilder(
        builder: (context, c) {
          final table = Table(border: border, defaultVerticalAlignment: TableCellVerticalAlignment.top, children: rows);
          if (c.hasBoundedWidth && columns * SafeHtmlText.minColumnWidth <= c.maxWidth) return table;
          final wide = SizedBox(width: columns * SafeHtmlText.minColumnWidth, child: table);
          if (!c.hasBoundedWidth) return wide;
          return SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.only(bottom: 8), child: wide);
        },
      ),
    );
  }
}
