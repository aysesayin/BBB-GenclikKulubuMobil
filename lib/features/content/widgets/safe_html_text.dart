import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../l10n/l10n.dart';
import '../content_links.dart';
import 'html_blocks.dart';

/// Temizlenmiş içerik HTML'i (SSS cevabı, haber gövdesi) için güvenli basit gösterim: paragraf, başlık, liste, alıntı,
/// kalın/italik/altı çizili, bağlantı ve görsel. Bağlantı uygulama ekranına ya da tarayıcıya gider ([openSiteHref]).
class SafeHtmlText extends StatefulWidget {
  const SafeHtmlText(this.html, {super.key, this.fontSize = 14, this.color, this.weight = FontWeight.w600});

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
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TextSpan _span(HtmlSpan s, TextStyle base, Color link) {
    var style = base.copyWith(
      fontWeight: s.bold ? FontWeight.w900 : null,
      fontStyle: s.italic ? FontStyle.italic : null,
      decoration: s.underline || s.href != null ? TextDecoration.underline : null,
    );
    final href = s.href;
    if (href == null) return TextSpan(text: s.text, style: style);
    style = style.copyWith(color: link, fontWeight: FontWeight.w800, decorationColor: link);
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

  Widget _block(HtmlBlock b, TextStyle base, AppPalette p) {
    TextSpan spans(TextStyle style) => TextSpan(children: [for (final s in b.spans) _span(s, style, p.accentText)]);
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
      case HtmlBlockType.image:
        final src = b.src!;
        final url = src.startsWith('/') ? '${ApiConfig.liveSiteUrl}$src' : src;
        final alt = b.alt ?? '';
        return Semantics(
          image: true,
          label: alt.isEmpty ? null : alt,
          excludeSemantics: alt.isEmpty,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.tile),
            child: CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: imageCacheWidth(context),
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        );
      case HtmlBlockType.paragraph:
        return Text.rich(spans(base));
    }
  }
}
