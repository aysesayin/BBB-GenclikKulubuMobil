import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../home_links.dart';
import 'home_icons.dart';

/// Banner karuseli: oran 1.75 (yükseklik = (genişlik − 40) / 1.75), noktalar,
/// otomatik ilerleme ("Hareketi azalt" açıkken kapalı). Her banner kendi `tone` vurgusunu taşır.
class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({super.key, required this.banners});

  final List<HomeBanner> banners;

  // TODO(varsayım): Otomatik geçiş aralığı tasarımda yok; 5 sn seçildi.
  static const interval = Duration(seconds: 5);

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  final _controller = PageController();
  Timer? _timer;
  int _index = 0;
  // Gizli sekme/örtülü sayfa ve arka plandaki uygulamada 5 sn'lik zamanlayıcı boşuna uyanıp pil harcamasın.
  bool _tickerOn = true;
  bool _resumed = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        final resumed = s == AppLifecycleState.resumed;
        if (resumed == _resumed) return;
        _resumed = resumed;
        _restartTimer();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerOn = TickerMode.of(context);
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_tickerOn || !_resumed || context.reduceMotion || widget.banners.length < 2) return;
    _timer = Timer.periodic(HomeBannerCarousel.interval, (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % widget.banners.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final n = widget.banners.length;
    return Semantics(
      container: true,
      label: l.homeHighlightsSemantics,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: LayoutBuilder(
          builder: (context, c) => Column(
            children: [
              SizedBox(
                height: (c.maxWidth / 1.75).roundToDouble(),
                child: NotificationListener<ScrollStartNotification>(
                  onNotification: (_) {
                    _restartTimer();
                    return false;
                  },
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: n,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (_, i) => _BannerCard(banner: widget.banners[i], position: l.homeBannerPosition(i + 1, n)),
                  ),
                ),
              ),
              if (n > 1)
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < n; i++)
                          AnimatedContainer(
                            duration: context.reduceMotion ? Duration.zero : AppDurations.fast,
                            margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                            width: i == _index ? 22 : 6,
                            height: 6,
                            decoration: BoxDecoration(color: i == _index ? p.teal : p.line, borderRadius: BorderRadius.circular(3)),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner başlığı: tasarımda 22 px, en çok üç satır. Kart oranı sabit olduğundan dar ekranda ya da büyük yazıda üç
/// satır kalan yüksekliğe sığmazsa yazı boyu, başlığın tamamı sığana dek adım adım küçülür (dikeyde kesilmez, sözcük
/// kaybolmaz). En küçük boyda da sığmazsa "…" ile kısalır ve bütün olarak küçültülür. Sığdığında (ör. 393 px,
/// ölçek 1) tasarımdaki boyutundadır.
class _BannerTitle extends StatelessWidget {
  const _BannerTitle(this.text, {required this.color, this.size = 22});

  final String text;
  final Color color;

  /// Tasarımdaki boy: çizimli kartta 22, fotoğraflı (daha dar sütunlu) kartta 20.
  final double size;

  static const _minSize = 14.0, _maxLines = 3;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final dir = Directionality.of(context);
    final scaled = MediaQuery.textScalerOf(context).scale(size);
    return LayoutBuilder(
      builder: (context, c) {
        bool fits(double size) {
          final tp = TextPainter(
            text: TextSpan(text: text, style: base.merge(AppTypography.display(size))),
            textDirection: dir,
            maxLines: _maxLines,
          )..layout(maxWidth: c.maxWidth);
          final ok = !tp.didExceedMaxLines && tp.height <= c.maxHeight;
          tp.dispose();
          return ok;
        }

        var size = scaled;
        while (size > _minSize && !fits(size)) {
          size = math.max(_minSize, size - 1);
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: c.maxWidth,
            child: Text(
              text,
              maxLines: _maxLines,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: AppTypography.display(size, color: color),
            ),
          ),
        );
      },
    );
  }
}

/// Ton renkleri: zemin · iki blob · metin · CTA zemin/metin. Fotoğraflı kartta ayrıca arkadaki ikinci çerçeve
/// ([ghost]) ve rozet ikonu ([badge]).
typedef _Tone = ({Color bg, Color b1, Color b2, Color fg, Color ctaBg, Color ctaFg, Color ghost, Color badge});

_Tone _toneOf(AppPalette p, String tone) => switch (tone) {
  'spin' => (bg: p.cta, b1: p.ctaShadow, b2: p.yelS, fg: p.onCta, ctaBg: p.onCta, ctaFg: p.cta, ghost: p.yelS, badge: p.onCta),
  'event' => (
    bg: p.isDark ? p.tealS : p.teal, b1: p.grn, b2: p.tealB, fg: p.paper, ctaBg: p.cta, ctaFg: p.onCta, ghost: p.grn, badge: p.teal,
  ),
  'opportunity' => (
    bg: p.isDark ? p.pinkS : p.pinkT, b1: p.pink, b2: p.cta, fg: p.paper, ctaBg: p.cta, ctaFg: p.onCta, ghost: p.pink, badge: p.pinkT,
  ),
  _ => (bg: p.buanFill, b1: p.coinMark, b2: p.cta, fg: p.onBuan, ctaBg: p.cta, ctaFg: p.onCta, ghost: p.coinMark, badge: p.buanFill),
};

/// Banner kartı. Fotoğrafı olan (öne çıkan tesis) kart "fotoğraf + marka çerçevesi" düzenindedir: tonun zemini ve
/// blobları üstünde sağda eğik, hafifçe süzülen çerçeveli fotoğraf ve köşesinde tür rozeti; solda ters renkli tür
/// etiketi, ad, ilçe ve oklu CTA. Fotoğrafsız kart (site slaytı, duyuru, kurs) çizimle gelir.
class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.banner, required this.position});

  final HomeBanner banner;
  final String position;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = _toneOf(p, banner.tone);
    final photo = banner.image;
    final w = p.paper.hex;
    final art = photo != null
        ? '<svg viewBox="0 0 353 202" preserveAspectRatio="xMidYMid slice">'
              '<path d="M220 -20c70 0 150 40 150 120s-60 130-140 120-100-60-90-130 10-110 80-110z" fill="${t.b1.hex}" '
              'fill-opacity="${banner.tone == 'spin' ? .45 : 1}"/>'
              '<path d="M290 120c30 0 60 20 55 50s-30 50-60 45-45-30-40-55 15-40 45-40z" fill="${t.b2.hex}"/>'
              '<circle cx="190" cy="186" r="4" fill="$w" fill-opacity=".5"/>'
              '<circle cx="342" cy="14" r="3" fill="$w" fill-opacity=".6"/></svg>'
        : '<svg viewBox="0 0 353 202" preserveAspectRatio="xMidYMid slice">'
              '<path d="M220 -20c70 0 150 40 150 120s-60 130-140 120-100-60-90-130 10-110 80-110z" fill="${t.b1.hex}"/>'
              '<path d="M290 120c30 0 60 20 55 50s-30 50-60 45-45-30-40-55 15-40 45-40z" fill="${t.b2.hex}"/>'
              '<circle cx="250" cy="70" r="38" fill="$w" fill-opacity=".18"/>'
              '<path d="M200 150 L250 60 L300 150 Z" fill="${p.secondary.hex}" fill-opacity=".9"/>'
              '<path d="M236 86 L250 60 L264 86 Z" fill="$w"/>'
              '<path d="M150 40 L340 20" stroke="$w" stroke-width="2" stroke-opacity=".7"/>'
              '<rect x="268" y="18" width="20" height="16" rx="4" fill="$w"/></svg>';
    final place = banner.place;
    return Semantics(
      button: true,
      label: [banner.title, ?place, position].join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => openLink(context, banner.link),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: ColoredBox(
            color: t.bg,
            child: LayoutBuilder(
              builder: (context, c) {
                // Fotoğraf çerçevesi tasarımda 353×202 kartta 136×146, sağdan 26, üstten 24; kartla orantılı büyür/küçülür.
                final frameH = c.maxHeight * .72, frameW = frameH * .93;
                final frameRight = c.maxWidth * .074, frameTop = c.maxHeight * .12;
                final textWidth = photo != null ? c.maxWidth - 18 - frameRight - frameW - 14 : c.maxWidth * .58;
                final cta = banner.ctaLabel;
                // Dar ekranda / büyük yazıda başlığa en az iki satır (14 px) kalsın: yer yetmezse önce ilçe satırı,
                // sonra üst etiket çizilmez. Ad ve CTA her zaman görünür.
                final scaler = MediaQuery.textScalerOf(context);
                final room = c.maxHeight - 36 - 34 - 8 - 6 - 14 * 1.1 * 2;
                final kickerH = banner.kicker.isEmpty ? 0.0 : scaler.scale(11) * 1.4 + 8;
                final placeH = scaler.scale(13) * 1.4 + 4;
                final showPlace = place != null && room - kickerH - placeH >= 0;
                final showKicker = banner.kicker.isNotEmpty && room - kickerH - (showPlace ? placeH : 0) >= 0;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: SvgArt(art, fit: BoxFit.cover, width: c.maxWidth, height: c.maxHeight),
                    ),
                    if (photo != null)
                      Positioned(
                        right: frameRight,
                        top: frameTop,
                        width: frameW,
                        height: frameH,
                        child: _PhotoFrame(url: photo, icon: banner.icon, tone: t),
                      ),
                    Positioned(
                      left: 18,
                      top: 18,
                      bottom: 18,
                      width: textWidth,
                      child: photo == null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                if (banner.kicker.isNotEmpty)
                                  _Kicker(banner.kicker, bg: p.paper.withValues(alpha: .18), fg: t.fg),
                                Flexible(child: _BannerTitle(banner.title, color: t.fg)),
                                if (cta != null) _Cta(cta, bg: t.ctaBg, fg: t.ctaFg),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Ters renkli etiket: 11 px yazı yarı saydam zeminde okunmuyordu (pembe zeminde 3,9:1).
                                      if (showKicker) ...[
                                        _Kicker(banner.kicker, bg: t.fg, fg: t.bg),
                                        const SizedBox(height: 6),
                                      ],
                                      Flexible(child: _BannerTitle(banner.title, color: t.fg, size: 20)),
                                      if (showPlace) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            AppIcon(AppIcons.pin, size: 14, color: t.fg),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                place,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.body(13, color: t.fg),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (cta != null) _Cta(cta, bg: t.ctaBg, fg: t.ctaFg, arrow: true),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker(this.text, {required this.bg, required this.fg});

  final String text;
  final Color bg, fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
    child: Text(
      trUpper(text),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.body(11, weight: FontWeight.w800, color: fg).copyWith(letterSpacing: .4),
    ),
  );
}

class _Cta extends StatelessWidget {
  const _Cta(this.label, {required this.bg, required this.fg, this.arrow = false});

  final String label;
  final Color bg, fg;

  /// Fotoğraflı kartta yazının ardında ok.
  final bool arrow;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    padding: EdgeInsets.only(left: 14, right: arrow ? 12 : 14),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(17)),
    // Fiyat gibi bilgi taşır ("8.000 BUAN ile al"): sığmazsa "…" ile kesilmez, küçülür.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, maxLines: 1, softWrap: false, style: AppTypography.body(13, weight: FontWeight.w900, color: fg)),
          if (arrow) ...[
            const SizedBox(width: 6),
            AppIcon(HomeIcons.arrowRight, size: 16, color: fg, strokeWidth: 2.6),
          ],
        ],
      ),
    ),
  );
}

/// Tesis fotoğrafı: beyaz çerçevede 5° eğik, arkasında −8° eğik tonlu ikinci çerçeve, sağ altta küçük tür rozeti.
/// Çerçeve 6 sn'de bir 5 px yükselip hafifçe döner ("Hareketi azalt" açıkken durur). Fotoğraf yüklenemezse çerçevede
/// tür ikonu görünür.
class _PhotoFrame extends StatefulWidget {
  const _PhotoFrame({required this.url, required this.icon, required this.tone});

  final String url;
  final String? icon;
  final _Tone tone;

  @override
  State<_PhotoFrame> createState() => _PhotoFrameState();
}

class _PhotoFrameState extends State<_PhotoFrame> with SingleTickerProviderStateMixin {
  late final _float = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  static const _deg = math.pi / 180;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _float
        ..stop()
        ..value = 0;
    } else if (!_float.isAnimating) {
      _float.repeat();
    }
  }

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = widget.tone;
    final icon = widget.icon;
    return LayoutBuilder(
      builder: (context, c) {
        final fallback = ColoredBox(
          color: t.ghost,
          child: icon == null ? null : Center(child: AppIcon(HomeIcons.of(icon), size: 36, color: t.badge)),
        );
        final frame = Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Transform.rotate(
                angle: -8 * _deg,
                child: DecoratedBox(decoration: BoxDecoration(color: t.ghost, borderRadius: BorderRadius.circular(18))),
              ),
            ),
            Positioned.fill(
              child: Transform.rotate(
                angle: 5 * _deg,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.paper,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [BoxShadow(color: Color(0x38141028), blurRadius: 20, offset: Offset(0, 10))],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: CachedNetworkImage(
                        imageUrl: widget.url,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        memCacheWidth: imageCacheWidth(context, width: c.maxWidth, height: c.maxHeight),
                        placeholder: (_, _) => ColoredBox(color: t.ghost),
                        errorWidget: (_, _, _) => fallback,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (icon != null)
              Positioned(
                right: -10,
                bottom: -12,
                child: Transform.rotate(
                  angle: -8 * _deg,
                  child: Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.paper,
                      shape: BoxShape.circle,
                      boxShadow: const [BoxShadow(color: Color(0x33141028), blurRadius: 10, offset: Offset(0, 4))],
                    ),
                    child: AppIcon(HomeIcons.of(icon), size: 20, color: t.badge),
                  ),
                ),
              ),
          ],
        );
        return RepaintBoundary(
          child: AnimatedBuilder(
            animation: _float,
            child: frame,
            builder: (context, child) {
              final s = (1 - math.cos(_float.value * 2 * math.pi)) / 2;
              return Transform.translate(
                offset: Offset(0, -5 * s),
                child: Transform.rotate(angle: -1.5 * _deg * s, child: child),
              );
            },
          ),
        );
      },
    );
  }
}
