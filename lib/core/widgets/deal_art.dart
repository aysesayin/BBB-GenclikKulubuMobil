import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_typography.dart';
import '../utils/haptics.dart';
import 'app_icon.dart';
import 'app_icons.dart';
import 'deal_art_painter.dart';

/// Fırsat görselinin yerleşimi. Çıkartma sağ altta, küçük: [heroRadius] yarıçapı (yüksekliğe oranla),
/// [inset] kenarının sağ ve alt kenara uzaklığı (px). [scale] sahnenin parçacık ölçeği (yüksekliğe oranla;
/// konfeti, yol, EKG çıkartmayla küçülmez). [printAt] basılı indirimin merkezi, [printSize] punto/yükseklik;
/// yazı en çok sahnenin yarısı genişliğinde. [cover] alttan sayfanın örttüğü şerit (px): kupon çerçevesi ve
/// çentikler görünen alana göre yerleşir.
enum DealArtLayout {
  /// Liste kartı (1050×360): sol üst indirim, sağ üst tip rozeti, sol altta logo karosu / BU'AN rozeti.
  card(.14, .25, Offset(16, 14), Offset(.42, .56), .68, 0),

  /// Ana sayfa kartı (262×90): logo karosu yok; çıkartma en sağ altta (sağdan 12, sol üstteki rozetle simetrik).
  compact(.168, .30, Offset(12, 10), Offset(.42, .60), .64, 0),

  /// Detay banner'ı (1400×800): üstte geri/paylaş/favori, altta 28 px sayfa örtüşmesi.
  banner(.112, .20, Offset(22, 44), Offset(.36, .62), .41, 28);

  const DealArtLayout(this.heroRadius, this.scale, this.inset, this.printAt, this.printSize, this.cover);
  final double heroRadius, scale, printSize, cover;
  final Offset inset, printAt;
}

/// Kupon kenarındaki bilet çentikleri: sol ve sağ kenarın ortasında yarım daire oyuk. Sahnenin altına
/// düz renk koyan yer (afiş yüklenene dek ton zemini) aynı biçimde kesilmeli, yoksa çentikten o renk görünür.
class DealTicketClipper extends CustomClipper<Path> {
  const DealTicketClipper(this.layout);

  final DealArtLayout layout;

  /// Çentik yarıçapı sahne ölçeğiyle büyür (liste kartında ~8 px).
  static double notchRadius(Size size, DealArtLayout layout) => 9 * size.height * layout.scale / 32;

  @override
  Path getClip(Size size) {
    final r = notchRadius(size, layout);
    final y = (size.height - layout.cover) / 2;
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()
        ..addOval(Rect.fromCircle(center: Offset(0, y), radius: r))
        ..addOval(Rect.fromCircle(center: Offset(size.width, y), radius: r)),
    );
  }

  @override
  bool shouldReclip(DealTicketClipper oldClipper) => oldClipper.layout != layout;
}

/// Kategoriye göre sahne efekti.
enum DealFx { road, confetti, steam, pages, orbit, bounce, ripple, sparkle, pulse, rise, flight }

/// Kategori kimliği (canlı `ULASIM`, örnek `cat-ulasim`) → ikon + efekt. Bilinmeyen kategori: etiket + pırıltı.
(String icon, DealFx fx) dealMotif(String category) {
  final id = category.toLowerCase();
  return switch (id.startsWith('cat-') ? id.substring(4) : id) {
    'ulasim' => (AppIcons.bus, DealFx.road),
    'eglence' => (AppIcons.game, DealFx.confetti),
    'yemek' => (AppIcons.food, DealFx.steam),
    'kitap' => (AppIcons.book, DealFx.pages),
    'egitim' => (AppIcons.cap, DealFx.orbit),
    'spor' => (AppIcons.ball, DealFx.bounce),
    'teknoloji' => (AppIcons.phone, DealFx.ripple),
    'guzellik' => (AppIcons.sparkle, DealFx.sparkle),
    'saglik' => (AppIcons.health, DealFx.pulse),
    'alisveris' => (AppIcons.bag, DealFx.rise),
    'turizm' => (AppIcons.globe, DealFx.flight),
    _ => (AppIcons.tag, DealFx.sparkle),
  };
}

/// Fırsat görseli yoksa çizilen canlı sahne, bir indirim kuponu gibi: kenarlarda bilet çentikleri, kesik
/// çizgili çerçeve, arkada akan para kâğıdı çizgileri, ortada basılı indirim ve kategoriye göre animasyonlu
/// çıkartma (otobüs yolda, yemekte buhar, eğlencede konfeti …).
/// "Hareketi azalt" / Kolay Mod'da tek kare durur. Dekoratiftir (ekran okuyucuya kapalı).
class DealArt extends StatefulWidget {
  const DealArt({super.key, required this.tone, this.category = '', this.label = '', this.seed = '', this.layout = DealArtLayout.card});

  /// 1–6 → `palette.tile1..tile6`.
  final int tone;
  final String category;

  /// İndirim metni ("%25", "1+1"); kuponun ortasına basılır. 6 karakteri aşarsa çizilmez.
  final String label;

  /// Fırsat kimliği: parçacık yerleri ve döngü evresi kartlar arasında farklı olsun.
  final String seed;
  final DealArtLayout layout;

  @override
  State<DealArt> createState() => _DealArtState();
}

class _DealArtState extends State<DealArt> with SingleTickerProviderStateMixin {
  /// Tüm döngüler bu sürenin tam katı: döngü dikişsiz döner.
  static const _cycle = Duration(seconds: 6);

  /// Hareketi azalt açıkken gösterilen kare (parlama dışında, çıkartma dinlenmede).
  static const _still = .32;

  late final AnimationController _c = AnimationController(vsync: this, duration: _cycle, value: _phase);
  ({String key, TextPainter ink, TextPainter shadow})? _print;

  double get _phase => (_seed & 0xffff) / 0x10000;

  /// String.hashCode çalıştırmalar arasında değişebilir; görsel tutarlılık için basit kararlı özet.
  int get _seed => widget.seed.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x3fffffff);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c
        ..stop()
        ..value = _still;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _disposePrint();
    super.dispose();
  }

  void _disposePrint() {
    _print?.ink.dispose();
    _print?.shadow.dispose();
    _print = null;
  }

  /// Basılı indirim (mürekkep + vurgu baskısı); etiket, boyut ya da renk değişince yeniden dizilir.
  ({TextPainter ink, TextPainter shadow})? _printFor(Size size, DealArtScheme s) {
    final text = widget.label.trim();
    if (text.isEmpty || text.length > 6) {
      _disposePrint();
      return null;
    }
    var fontSize = size.height * widget.layout.printSize;
    final key = '$text|$fontSize|${size.width}|${s.printInk.toARGB32()}|${s.printShadow.toARGB32()}';
    if (_print case final p? when p.key == key) return (ink: p.ink, shadow: p.shadow);
    _disposePrint();
    TextPainter make(Color color) => TextPainter(
      text: TextSpan(
        text: text,
        style: AppTypography.display(fontSize, weight: FontWeight.w800, height: 1, color: color),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var ink = make(s.printInk);
    // Uzun etiket ("10 TL") kuponun yarısını aşmasın.
    final maxW = size.width * .5;
    if (ink.width > maxW) {
      fontSize *= maxW / ink.width;
      ink.dispose();
      ink = make(s.printInk);
    }
    final shadow = make(s.printShadow);
    _print = (key: key, ink: ink, shadow: shadow);
    return (ink: ink, shadow: shadow);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = DealArtScheme.of(p, widget.tone);
    final (icon, fx) = dealMotif(widget.category);
    final reduce = context.reduceMotion;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ClipPath(
          clipper: DealTicketClipper(widget.layout),
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.biggest;
              final geo = DealGeo(size, widget.layout);
              final printed = _printFor(size, scheme);
              final sticker = _Sticker(icon: icon, radius: geo.r, scheme: scheme);
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: DealArtPainter(t: _c, scheme: scheme, fx: fx, layout: widget.layout, seed: _seed, printed: printed),
                  ),
                  Positioned.fromRect(
                    rect: Rect.fromCircle(center: geo.c, radius: geo.r),
                    child: TweenAnimationBuilder<double>(
                      // Kart ekrana girince çıkartma "pop" eder.
                      tween: Tween(begin: reduce ? 1 : .5, end: 1),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.easeOutBack,
                      builder: (context, pop, child) => Transform.scale(scale: pop, child: child),
                      child: AnimatedBuilder(
                        animation: _c,
                        child: sticker,
                        builder: (context, child) {
                          final m = heroMotion(fx, _c.value, geo);
                          return Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..translateByDouble(m.dx, m.dy, 0, 1)
                              ..rotateZ(m.rot)
                              ..scaleByDouble(m.sx, m.sy, 1, 1),
                            child: child,
                          );
                        },
                      ),
                    ),
                  ),
                  CustomPaint(
                    painter: DealArtPainter(t: _c, scheme: scheme, fx: fx, layout: widget.layout, seed: _seed, front: true),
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

/// Beyaz yuvarlak çıkartma: vurgu renginde kenar, gölge, ortada kategori ikonu (çıkartmanın %43'ü).
class _Sticker extends StatelessWidget {
  const _Sticker({required this.icon, required this.radius, required this.scheme});

  final String icon;
  final double radius;
  final DealArtScheme scheme;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: scheme.paper,
      shape: BoxShape.circle,
      border: Border.all(color: scheme.a1, width: math.max(2, radius * .08)),
      boxShadow: [BoxShadow(color: scheme.ink.withValues(alpha: .2), blurRadius: radius * .45, offset: Offset(0, radius * .14))],
    ),
    child: Center(
      child: AppIcon(icon, size: radius * .86, color: scheme.ink, strokeWidth: 2.1),
    ),
  );
}
