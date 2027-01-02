import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../data/models/theme/theme_strip.dart';
import '../data/strip_art.dart';
import '../effect/effect_off_button.dart';
import '../effect/particle_field.dart';
import '../strip_colors.dart';
import '../strip_layout.dart';
import '../theme_strip_controller.dart';
import 'strip_painters.dart';
import 'strip_text.dart';

/// Kutlama şeridi (GK-117): sitede menünün altındaki şeridin aynısı. Tam genişlikte, köşesiz; sağdan sola dilde de soldan
/// sağa çizilir, koyu temada rengi değişmez. Süsler ekran okuyucudan gizlidir, yalnız metin (ya da mahyanın yazısı) okunur.
class ThemeStripView extends StatelessWidget {
  const ThemeStripView({super.key, required this.strip, this.controller});

  final ThemeStrip strip;

  /// Verilirse ve efekt çalışıyorsa sağ üst köşede kapatma düğmesi durur.
  final ThemeStripController? controller;

  @override
  Widget build(BuildContext context) {
    final off = controller?.effect != null && !context.reduceMotion;
    final pageDirection = Directionality.of(context);
    final palette = context.palette;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, c) {
            final m = StripMetrics(c.maxWidth, effect: ThemeEffect.byCode(strip.effect) != null);
            final plan = stripPlan(strip);
            final band = plan.kind == StripKind.band;
            final colors = StripColors.of(strip);
            final body = band ? _band(m) : _body(m, colors, plan);
            if (!off) return body;
            return Stack(
              children: [
                body,
                // Şerit alçaksa (çizgi, bant görseli) dokunma alanı şeridin boyu kadardır.
                Positioned.directional(
                  textDirection: band ? pageDirection : TextDirection.ltr,
                  end: 0,
                  top: 0,
                  height: band ? m.bandHeight : (plan.kind == StripKind.line ? m.lineHeight : EffectOffButton.touch),
                  child: Directionality(
                    textDirection: band ? pageDirection : TextDirection.ltr,
                    child: EffectOffButton(
                      controller: controller!,
                      ground: band ? palette.sf : colors.ground,
                      ink: band ? palette.ink : colors.text,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _body(StripMetrics m, StripColors colors, ({StripKind kind, String? ornament}) plan) => ColoredBox(
    color: colors.ground,
    child: switch (plan.kind) {
      StripKind.mahya => _mahya(m, colors),
      StripKind.content => _content(m, colors, plan.ornament),
      _ => SizedBox(width: double.infinity, height: m.lineHeight),
    },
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
                  padding: EdgeInsets.only(left: both ? side + m.gutter : side, right: both ? side + m.gutter : 0),
                  child: Padding(
                    padding: m.wide
                        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                        : EdgeInsets.fromLTRB(8, 10, m.textEnd, 10),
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
          if (both) Positioned(right: m.gutter, top: 0, bottom: 0, width: side, child: paint(right: true)),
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
