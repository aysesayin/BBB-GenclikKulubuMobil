import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/models/theme/theme_strip.dart';
import '../data/strip_art.dart';
import '../strip_colors.dart';
import '../strip_layout.dart';
import 'strip_painters.dart';
import 'strip_text.dart';

/// Kutlama şeridi (GK-117): sitede menünün altındaki şeridin aynısı. Tam genişlikte, köşesiz; sağdan sola dilde de soldan
/// sağa çizilir, koyu temada rengi değişmez. Süsler ekran okuyucudan gizlidir, yalnız metin (ya da mahyanın yazısı) okunur.
class ThemeStripView extends StatelessWidget {
  const ThemeStripView({super.key, required this.strip});

  final ThemeStrip strip;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, c) {
          final m = StripMetrics(c.maxWidth);
          final plan = stripPlan(strip);
          if (plan.kind == StripKind.band) return _band(m);
          final colors = StripColors.of(strip);
          return ColoredBox(
            color: colors.ground,
            child: switch (plan.kind) {
              StripKind.mahya => _mahya(m, colors),
              StripKind.content => _content(m, colors, plan.ornament),
              _ => const SizedBox(width: double.infinity, height: StripMetrics.lineHeight),
            },
          );
        },
      ),
    ),
  );

  Widget _band(StripMetrics m) => SizedBox(
    width: double.infinity,
    height: m.bandHeight,
    child: ExcludeSemantics(
      child: CachedNetworkImage(
        imageUrl: Uri.parse(ApiConfig.liveBaseUrl)
            .resolve(strip.bandImage!)
            .replace(queryParameters: {'boy': '800'})
            .toString(),
        fit: BoxFit.cover,
        fadeInDuration: Duration.zero,
        placeholder: (_, _) => const SizedBox.shrink(),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      ),
    ),
  );

  Widget _mahya(StripMetrics m, StripColors colors) {
    final mahya = StripArt.instance.mahya(strip.code, wide: m.wide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          image: true,
          attributedLabel: stripLabel(mahya.label),
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: StripMetrics.minHeight,
            child: CustomPaint(painter: MahyaPainter(mahya: mahya, colors: colors, wide: m.wide)),
          ),
        ),
        if (strip.subtitle.isNotEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: _subtitle(m, colors, TextAlign.center)),
      ],
    );
  }

  Widget _content(StripMetrics m, StripColors colors, String? ornament) {
    final hasText = strip.title.isNotEmpty || strip.subtitle.isNotEmpty;
    final side = m.side(hasText: hasText);
    // Dar şeritte metin varken süs yalnız solda; yanın yeri süs yokken de ayrılır.
    final both = m.wide || !hasText;
    Widget paint({required bool right}) => CustomPaint(
      painter: StripSidePainter(ornament: ornament!, colors: colors, right: right, compact: !m.wide),
    );
    final align = m.wide ? TextAlign.center : TextAlign.left;
    return Stack(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: StripMetrics.minHeight, minWidth: double.infinity),
          child: !hasText
              ? null
              : Padding(
                  padding: EdgeInsets.only(left: side, right: both ? side : 0),
                  child: Padding(
                    padding: m.wide
                        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                        : const EdgeInsets.fromLTRB(8, 10, 14, 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (strip.title.isNotEmpty)
                          StripText(
                            strip.title,
                            align: align,
                            style: AppTypography.body(m.titleSize, weight: FontWeight.w800, height: 1.25, color: colors.text),
                          ),
                        if (strip.title.isNotEmpty && strip.subtitle.isNotEmpty) const SizedBox(height: 2),
                        if (strip.subtitle.isNotEmpty) _subtitle(m, colors, align),
                      ],
                    ),
                  ),
                ),
        ),
        if (ornament != null) ...[
          Positioned(left: 0, top: 0, bottom: 0, width: side, child: paint(right: false)),
          if (both) Positioned(right: 0, top: 0, bottom: 0, width: side, child: paint(right: true)),
        ],
      ],
    );
  }

  Widget _subtitle(StripMetrics m, StripColors colors, TextAlign align) => StripText(
    strip.subtitle,
    align: align,
    style: AppTypography.body(m.subtitleSize, weight: FontWeight.w600, height: 1.4, color: colors.text),
  );
}
