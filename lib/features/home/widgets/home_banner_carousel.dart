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
import 'home_facility_sticker.dart';
import 'home_hero_scene.dart';
import 'home_icons.dart';

/// Banner karuseli: oran 1.75 (yükseklik = (genişlik − 40) / 1.75), noktalar,
/// otomatik ilerleme ("Hareketi azalt" ve ekran okuyucu açıkken kapalı). WCAG 2.2.2 / 2.5.1: otomatik geçiş
/// durdurulabilir (düğme; karuselde odak varken de durur), noktalara dokunarak afiş seçilir (kaydırmak şart değil). Her banner kendi `tone` zeminini ve `scene` çizimini taşır.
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
  // Kişi durdurdu / karuselde klavye odağı var: otomatik geçiş yok.
  bool _paused = false, _focused = false;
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

  /// Otomatik geçiş açık mı: hareket azaltılmamış, ekran okuyucu kapalı, birden çok afiş.
  bool get _autoplay =>
      widget.banners.length > 1 && !context.reduceMotion && !(MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (!mounted || !_tickerOn || !_resumed || !_autoplay || _paused || _focused) return;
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

  void _goTo(int i) {
    if (!_controller.hasClients) return;
    _controller.animateToPage(i, duration: context.reduceMotion ? const Duration(milliseconds: 1) : const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    _restartTimer();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final n = widget.banners.length;
    final autoplay = _autoplay;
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
                // Afişlerden birinde klavye odağı varken otomatik geçiş durur (odaklı kart kaymasın).
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (f) {
                    _focused = f;
                    _restartTimer();
                  },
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
              ),
              if (n > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Noktalar dokunulabilir (en az 24 px hedef): kaydırmadan afiş seçilir. Pasif nokta zeminde ≥ 3:1.
                      for (var i = 0; i < n; i++)
                        Pressable(
                          onTap: i == _index ? null : () => _goTo(i),
                          selected: i == _index,
                          scale: PressScale.none,
                          overlay: false,
                          borderRadius: BorderRadius.circular(12),
                          semanticLabel: l.homeBannerPosition(i + 1, n),
                          child: SizedBox(
                            height: 28,
                            child: Center(
                              child: AnimatedContainer(
                                duration: context.reduceMotion ? Duration.zero : AppDurations.fast,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                width: i == _index ? 22 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: i == _index ? p.teal : p.borderStrong,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (autoplay) ...[
                        const SizedBox(width: 4),
                        AppIconButton(
                          icon: _paused ? AppIcons.play : AppIcons.pause,
                          semanticLabel: _paused ? l.a11yAutoplayPlay : l.a11yAutoplayPause,
                          size: 32,
                          iconSize: 16,
                          color: p.mut,
                          onPressed: () {
                            setState(() => _paused = !_paused);
                            _restartTimer();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner başlığı: beyaz, hafif sağa eğik (sitedeki gibi `skewX(-4deg)`), en çok üç satır. Kart oranı sabit olduğundan
/// dar ekranda ya da büyük yazıda üç satır kalan yüksekliğe sığmazsa yazı boyu, başlığın tamamı sığana dek adım adım
/// küçülür (dikeyde kesilmez, sözcük kaybolmaz). En küçük boyda da sığmazsa "…" ile kısalır ve bütün olarak küçültülür.
/// Sığdığında (ör. 393 px, ölçek 1) tasarımdaki boyutundadır.
class _BannerTitle extends StatelessWidget {
  const _BannerTitle(this.text, {required this.size, required this.height, required this.letterSpacing});

  final String text;

  /// Tasarımdaki boy: slaytta 27, tesis kartında (daha dar sütun, uzun ad) 22.
  final double size;
  final double height, letterSpacing;

  static const _minSize = 14.0, _maxLines = 3;
  static const _skew = -4 * math.pi / 180;
  static const _shadow = [Shadow(color: Color(0x2E000000), offset: Offset(0, 4), blurRadius: 24)];

  TextStyle _style(double size) => AppTypography.display(
    size,
    color: const Color(0xFFFFFFFF),
    height: height,
  ).copyWith(letterSpacing: letterSpacing, shadows: _shadow);

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final dir = Directionality.of(context);
    final scaled = MediaQuery.textScalerOf(context).scale(size);
    return LayoutBuilder(
      builder: (context, c) {
        bool fits(double size) {
          final tp = TextPainter(
            text: TextSpan(text: text, style: base.merge(_style(size))),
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
            child: Transform(
              transform: Matrix4.skewX(_skew),
              alignment: Alignment.center,
              child: Text(
                text,
                maxLines: _maxLines,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: _style(size),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Sitedeki hero zemini (`tokens.css` `--hero-1…4`): 135° geçiş ve vurgu rengi (etiket noktası, hale, yıldızlar).
typedef _Hero = ({List<Color> colors, List<double> stops, Color accent});

const _heroes = <String, _Hero>{
  // Kulüp: gençlik merkezleri ve fırsatlar.
  'opportunity': (
    colors: [Color(0xFF2BB3C0), Color(0xFF57C08A), Color(0xFF8CC63F)],
    stops: [0, .52, 1],
    accent: Color(0xFF3FE0DA),
  ),
  // Havuz: havuzlar, kurslar.
  'event': (
    colors: [Color(0xFF0F6E8C), Color(0xFF1F9BB5), Color(0xFF4FD4E0)],
    stops: [0, .46, 1],
    accent: Color(0xFF8DF0FF),
  ),
  // Spor: spor okulları ve tesisleri.
  'spin': (
    colors: [Color(0xFF3D6B1F), Color(0xFF6EA52F), Color(0xFFA8D24A)],
    stops: [0, .48, 1],
    accent: Color(0xFFDCF96F),
  ),
  'buan': (
    colors: [Color(0xFF4A0850), Color(0xFF7D1B86), Color(0xFFC45AA0)],
    stops: [0, .46, 1],
    accent: Color(0xFFFFB3E6),
  ),
};

_Hero _heroOf(String tone) => _heroes[tone] ?? _heroes['buan']!;

/// Zemindeki üç yumuşak leke (sitedeki hero blob'ları) — 353×202 tasarım karesinde.
String _blobs(Color accent) =>
    '<svg viewBox="0 0 353 202"><ellipse cx="60" cy="10" rx="96" ry="72" fill="${accent.hex}" fill-opacity=".4"/>'
    '<ellipse cx="330" cy="200" rx="110" ry="80" fill="#A8E6CF" fill-opacity=".45"/>'
    '<circle cx="180" cy="190" r="50" fill="#7FB3C0" fill-opacity=".4"/></svg>';

/// Tesis fotoğrafının arkasındaki hale: sahnelerdeki gibi saydam daire ve kesik çizgili halka.
String _halo(Color accent) =>
    '<svg viewBox="0 0 353 202"><circle cx="268" cy="100" r="80" fill="${accent.hex}" fill-opacity=".13"/>'
    '<circle cx="268" cy="100" r="80" fill="none" stroke="${accent.hex}" stroke-opacity=".3" stroke-width="1.5" '
    'stroke-dasharray="3 6"/></svg>';

/// Metin okunsun diye zeminin üstündeki koyu örtü (sitede `rgba(8,6,20,.45)`).
const _scrim = Color(0x73080614);

/// Banner kartı, sitedeki hero'nun küçük hâli (S1): tonun geçişi, lekeler ve koyu örtü; solda noktalı üst etiket,
/// eğik beyaz başlık ve gölgeli sarı CTA. Sağda slaytın sahnesi ([HomeHeroScene]; sahnesiz duyuru/kursta genel sahne).
/// Fotoğraflı (öne çıkan tesis) kart T1 düzenindedir: halenin önünde beyaz çerçevede eğik fotoğraf, köşesinde türüne
/// göre süzülen çıkartma ([HomeFacilitySticker]); başlığın altında ilçe. Hareketler tek saatten akar ve "Hareketi
/// azalt" açıkken durur.
class _BannerCard extends StatefulWidget {
  const _BannerCard({required this.banner, required this.position});

  final HomeBanner banner;
  final String position;

  @override
  State<_BannerCard> createState() => _BannerCardState();
}

class _BannerCardState extends State<_BannerCard> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this, duration: HomeHeroScene.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _clock
        ..stop()
        ..value = 0;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final banner = widget.banner;
    final hero = _heroOf(banner.tone);
    final photo = banner.image;
    final place = banner.place;
    final cta = banner.ctaLabel;
    return Pressable(
      onTap: () => openLink(context, banner.link),
      borderRadius: BorderRadius.circular(26),
      // Koyu sahne / fotoğraf zemin: örtü açık renkte ki basış görünsün.
      overlayColor: const Color(0xFFFFFFFF),
      // Görünen eylem metni de adda (WCAG 2.5.3): "8.000 BUAN ile al" diyerek açılabilir.
      semanticLabel: [if (banner.kicker.isNotEmpty) banner.kicker, banner.title, ?place, ?cta, widget.position].join(', '),
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth, h = c.maxHeight, s = w / 353;
              // CSS'teki 135° geçiş: köşeler %0 ve %100'e denk gelir, çizgi 45° eğimlidir (kart kare olmasa da).
              final k = .5 * (w + h);
              final sticker = HomeFacilitySticker.designSize(banner.icon);
              // Dar ekranda / büyük yazıda başlığa en az iki satır (14 px) kalsın: yer yetmezse önce ilçe satırı,
              // sonra üst etiket çizilmez. Ad ve CTA her zaman görünür.
              final scaler = MediaQuery.textScalerOf(context);
              final room = h - 36 - 38 - 8 - 14 * 1.1 * 2;
              final kickerH = banner.kicker.isEmpty ? 0.0 : scaler.scale(11) * 1.4 + 8 + 8;
              final placeH = scaler.scale(13) * 1.4 + 8;
              final showPlace = photo != null && place != null && room - kickerH - placeH >= 0;
              final showKicker = banner.kicker.isNotEmpty && (photo == null || room - kickerH >= 0);
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(-k / w, -k / h),
                          end: Alignment(k / w, k / h),
                          colors: hero.colors,
                          stops: hero.stops,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: SvgArt(_blobs(hero.accent), fit: BoxFit.fill, width: w, height: h),
                  ),
                  const Positioned.fill(child: ColoredBox(color: _scrim)),
                  if (photo == null)
                    Positioned(
                      right: -4 * s,
                      top: 4 * s,
                      width: 186 * s,
                      height: 200 * s,
                      child: HomeHeroScene(
                        scene: banner.scene,
                        accent: hero.accent,
                        clock: _clock,
                        poolSlot: l.homeHeroPoolSlot,
                        schoolSlot: l.homeHeroSchoolSlot,
                      ),
                    )
                  else ...[
                    Positioned.fill(
                      child: SvgArt(_halo(hero.accent), fit: BoxFit.fill, width: w, height: h),
                    ),
                    Positioned(
                      right: 22 * s,
                      top: 20 * s,
                      width: 132 * s,
                      height: 150 * s,
                      child: _Bob(
                        clock: _clock,
                        period: 6,
                        lift: 4 * s,
                        child: _Photo(url: photo, icon: banner.icon, hero: hero),
                      ),
                    ),
                    // Çıkartma fotoğrafın sol alt köşesinde (tasarımda merkezi 206, 147).
                    Positioned(
                      left: (206 - sticker.width / 2) * s,
                      top: (147 - sticker.height / 2) * s,
                      child: _Bob(
                        clock: _clock,
                        period: 4.5,
                        lift: 5 * s,
                        child: HomeFacilitySticker(banner.icon, scale: s),
                      ),
                    ),
                  ],
                  Positioned(
                    left: 18,
                    top: 18,
                    bottom: 18,
                    width: (photo == null ? 168 : 158) * s,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (showKicker) ...[
                                _Kicker(banner.kicker, accent: hero.accent, clock: _clock),
                                SizedBox(height: photo == null ? 10 : 8),
                              ],
                              Flexible(
                                child: photo == null
                                    ? _BannerTitle(banner.title, size: 27, height: .98, letterSpacing: -.5)
                                    : _BannerTitle(banner.title, size: 22, height: 1, letterSpacing: -.3),
                              ),
                              if (showPlace) ...[
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const AppIcon(AppIcons.pin, size: 14, color: Color(0xFFFFFFFF)),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        place,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body(
                                          13,
                                          weight: FontWeight.w800,
                                          color: const Color(0xFFFFFFFF),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (cta != null) _Cta(cta),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Saatten akan yavaş yükselip inme ([heroBob]); süzülen parça kendi katmanında, her karede yalnız konumu değişir.
class _Bob extends StatelessWidget {
  const _Bob({required this.clock, required this.period, required this.lift, required this.child});

  final Animation<double> clock;

  /// Bir iniş-çıkışın süresi (sn) ve en yüksek noktadaki kayma (px).
  final double period, lift;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clock,
    child: RepaintBoundary(child: child),
    builder: (context, child) => Transform.translate(
      offset: Offset(0, -lift * heroBob(clock.value * HomeHeroScene.period.inMilliseconds / 1000, period)),
      child: child,
    ),
  );
}

/// Üst etiket: koyu yarı saydam hap, solunda vurgu renginde yavaşça yanıp sönen nokta (sitedeki gibi).
class _Kicker extends StatelessWidget {
  const _Kicker(this.text, {required this.accent, required this.clock});

  final String text;
  final Color accent;
  final Animation<double> clock;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
    decoration: BoxDecoration(color: const Color(0x4D000000), borderRadius: BorderRadius.circular(12)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: clock,
          child: SizedBox.square(
            dimension: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
          ),
          builder: (context, child) => Opacity(
            opacity: 1 - .65 * heroBob(clock.value * HomeHeroScene.period.inMilliseconds / 1000, 1.8),
            child: child,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            trUpper(text),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(
              11,
              weight: FontWeight.w900,
              color: const Color(0xFFFFFFFF),
            ).copyWith(letterSpacing: .5),
          ),
        ),
      ],
    ),
  );
}

/// Sarı CTA, altında koyu sarı "basılabilir" gölge (sitedeki buton).
class _Cta extends StatelessWidget {
  const _Cta(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.cta,
        borderRadius: BorderRadius.circular(17),
        boxShadow: [BoxShadow(color: p.ctaShadow, offset: const Offset(0, 4))],
      ),
      // Fiyat gibi bilgi taşır ("8.000 BUAN ile al"): sığmazsa "…" ile kesilmez, küçülür.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: AppTypography.body(13, weight: FontWeight.w900, color: p.onCta),
        ),
      ),
    );
  }
}

/// Tesis fotoğrafı (T1): beyaz çerçevede 5° sola eğik, gölgeli. Yüklenemezse vurgunun açık tonunda tür ikonu.
class _Photo extends StatelessWidget {
  const _Photo({required this.url, required this.icon, required this.hero});

  final String url;
  final String? icon;
  final _Hero hero;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final s = c.maxWidth / 132;
      final icon = this.icon;
      final tint = Color.alphaBlend(hero.accent.withValues(alpha: .35), const Color(0xFFFFFFFF));
      final fallback = ColoredBox(
        color: tint,
        child: icon == null
            ? null
            : Center(
                child: AppIcon(HomeIcons.of(icon), size: 36 * s, color: hero.colors.first),
              ),
      );
      return Transform.rotate(
        angle: -5 * math.pi / 180,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(16 * s),
            boxShadow: [BoxShadow(color: const Color(0x47000000), blurRadius: 26 * s, offset: Offset(0, 12 * s))],
          ),
          child: Padding(
            padding: EdgeInsets.all(5 * s),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11 * s),
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                memCacheWidth: imageCacheWidth(context, width: c.maxWidth, height: c.maxHeight),
                placeholder: (_, _) => ColoredBox(color: tint),
                errorWidget: (_, _, _) => fallback,
              ),
            ),
          ),
        ),
      );
    },
  );
}
