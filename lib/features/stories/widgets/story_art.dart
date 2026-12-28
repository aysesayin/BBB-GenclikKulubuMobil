import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/stories/story.dart';
import '../../../l10n/l10n.dart';
import '../../home/widgets/home_hero_scene.dart';
import '../../opportunities/widgets/opp_icons.dart';
import '../../opportunities/widgets/opp_style.dart';
import '../../services/widgets/services_icons.dart';

part 'cards/lesson_card.dart';
part 'cards/waitlist_card.dart';
part 'cards/claim_card.dart';

/// Hikâye segmentinin görseli (15 Ara 2026). Her türde içeriğin bilgisini taşıyan tek bir nesne, yumuşak gölgeli ve
/// hafif eğik, türün renginde sade bir zeminde (geçiş, ince nokta dokusu, arkadan ışık):
/// - fırsat: fırsat kartı: iş ortağı, kategori, büyük indirim, son gün ve kullanım (kasada QR / kod) koçanı;
/// - etkinlik: bilet: koçanda gün, ay ve haftanın günü; gövdede kategori, saat ve barkod;
/// - kurs: ders kartı: dalın ikonu ve adı, haftanın ders günleri, saat ve yaş aralığı;
/// - haber: gazete kupürü; duyuru: iğneli pano notu (tarihli);
///
/// Canlıda yüklenmiş görsel ([StorySlide.imageUrl]) varsa beyaz çerçeveli eğik fotoğraf kartı; yüklenirken ve
/// açılmazsa türün nesnesi. Renkler sabit (iki temada aynı). "Hareketi azalt"ta durur. Ekran okuyucuya kapalı
/// (bilgi alttaki yazıda).
class StoryArt extends StatefulWidget {
  const StoryArt({super.key, required this.slide});

  final StorySlide slide;

  /// Sahnesi olan segment mi? Olmayan (eski / örnek hikâye) [StorySlide.theme] zeminiyle çizilir.
  static bool covers(StorySlide slide) => _kinds.contains(slide.art);

  static const _kinds = {'deal', 'event', 'registration', 'news', 'announcement', 'lesson', 'waitlist', 'claim'};

  @override
  State<StoryArt> createState() => _StoryArtState();
}

class _StoryArtState extends State<StoryArt> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: HomeHeroScene.period);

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

  /// Türün nesnesi ve zemini.
  ({_Look look, Widget art}) _scene(StorySlide s) => switch (s.art) {
    'deal' => (look: _deal, art: _Float(clock: _clock, child: _Fit(_Voucher.size, _Voucher(slide: s)))),
    'event' => (look: _event, art: _Float(clock: _clock, child: _Fit(_Ticket.size, _Ticket(slide: s)))),
    'registration' => (look: _course, art: _Float(clock: _clock, child: _Fit(_Course.size, _Course(slide: s)))),
    'news' => (look: _news, art: _Float(clock: _clock, child: _Fit(_Clipping.size, _Clipping(slide: s)))),
    'lesson' => (look: _lessonLook, art: _Float(clock: _clock, child: _Fit(_LessonCard.size, _LessonCard(slide: s)))),
    'waitlist' => (look: _waitlistLook, art: _Float(clock: _clock, child: _Fit(_WaitlistCard.size, _WaitlistCard(slide: s)))),
    'claim' => (look: _claimLook, art: _Float(clock: _clock, child: _Fit(_ClaimCard.size, _ClaimCard(slide: s)))),
    _ => (look: _buan, art: _Float(clock: _clock, angle: 2.5, child: _Fit(_Notice.size, _Notice(slide: s)))),
  };

  @override
  Widget build(BuildContext context) {
    final s = widget.slide;
    final (:look, art: fallback) = _scene(s);
    final art = switch (s.imageUrl) {
      final url? when url.isNotEmpty => _Photo(
        url: url,
        aspect: s.art == 'deal' ? 1.75 : 4 / 3,
        clock: _clock,
        fallback: fallback,
      ),
      _ => fallback,
    };
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: LayoutBuilder(
          builder: (context, c) {
            final top = MediaQuery.paddingOf(context).top + 68;
            final height = c.maxHeight * .44;
            final glow = math.min(c.maxWidth * 1.15, height * 1.6);
            return Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: look.colors,
                      stops: const [0, .55, 1],
                    ),
                  ),
                ),
                const CustomPaint(painter: _Dots()),
                // Nesnenin ardındaki yumuşak ışık.
                Positioned(
                  left: (c.maxWidth - glow) / 2,
                  top: top + height / 2 - glow / 2,
                  width: glow,
                  height: glow,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [look.accent.withValues(alpha: .38), look.accent.withValues(alpha: 0)]),
                    ),
                  ),
                ),
                // Nesne üstteki başlık ile alttaki yazı arasında (ekranın ~%44'ü).
                Positioned(top: top, left: 20, right: 20, height: height, child: RepaintBoundary(child: art)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Sahnenin zemini: 135° geçiş ve vurgu (arkadaki ışık).
typedef _Look = ({List<Color> colors, Color accent});

// Sitedeki hero zeminleri (kulüp, havuz, spor, BU'AN) ve halka renklerinden türetilenler; koyu uçtan açığa.
const _Look _buan = (colors: [Color(0xFF3B0641), Color(0xFF6A1773), Color(0xFFB04E91)], accent: Color(0xFFFFB3E6));
const _Look _deal = (colors: [Color(0xFF6E0E40), Color(0xFFB72E6E), Color(0xFFE9729F)], accent: Color(0xFFFFC2DC));
const _Look _event = (colors: [Color(0xFF084A3C), Color(0xFF167F5B), Color(0xFF5CBF83)], accent: Color(0xFFB8F2C9));
const _Look _course = (colors: [Color(0xFF7A3F00), Color(0xFFC27600), Color(0xFFF2B33D)], accent: Color(0xFFFFE3A0));
const _Look _news = (colors: [Color(0xFF0A4252), Color(0xFF16758C), Color(0xFF3FB0C2)], accent: Color(0xFF9BEFFA));

const _ink = Color(0xFF16141F);
// Beyaz kart üzerinde ≥ 4.5:1 (WCAG 1.4.3).
const _muted = Color(0xFF6F6C7A);
const _line = Color(0xFFE8E5EE);
const _paper = Color(0xFFFFFFFF);

/// Kart nesnelerinin gölgesi.
const _shadow = Color(0x80000000);

String _lang(BuildContext context) => Localizations.localeOf(context).languageCode;

/// Hafif eğik, yavaşça süzülen nesne ("Hareketi azalt"ta durur).
class _Float extends StatelessWidget {
  const _Float({required this.clock, required this.child, this.angle = -3});

  final Animation<double> clock;
  final double angle;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clock,
    builder: (_, child) => Transform.translate(
      offset: Offset(0, -5 * heroBob(clock.value * HomeHeroScene.period.inMilliseconds / 1000, 6)),
      child: child,
    ),
    child: Transform.rotate(angle: angle * math.pi / 180, child: child),
  );
}

/// Tasarım ölçüsündeki ([size]) nesneyi bölgeye sığdırır (genişliğin en çok %88'i).
class _Fit extends StatelessWidget {
  const _Fit(this.size, this.child);

  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final scale = math.min(c.maxWidth * .88 / size.width, c.maxHeight * .86 / size.height);
      return Center(
        child: SizedBox(
          width: size.width * scale,
          height: size.height * scale,
          child: FittedBox(child: SizedBox.fromSize(size: size, child: child)),
        ),
      );
    },
  );
}

/// Zemindeki ince nokta dokusu: üstte belirgin, aşağı doğru kaybolur.
class _Dots extends CustomPainter {
  const _Dots();

  @override
  void paint(Canvas canvas, Size size) {
    const step = 22.0;
    final paint = Paint();
    for (var y = step / 2; y < size.height * .62; y += step) {
      final fade = 1 - y / (size.height * .62);
      paint.color = Color.fromRGBO(255, 255, 255, .13 * fade);
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots oldDelegate) => false;
}

// ── Fırsat ──────────────────────────────────────────────────────────────────────────────────────────────

/// Fırsat kartı: solda iş ortağının logosu ve adı, kategori, büyük indirim ve son gün; sağda kullanım koçanı
/// (kasada QR ya da indirim kodu), kesik çizgi ve çentikler.
class _Voucher extends StatelessWidget {
  const _Voucher({required this.slide});

  final StorySlide slide;

  static const size = Size(340, 196);
  static const _stub = 96.0;
  static const _berry = Color(0xFF8E1450);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final qr = slide.usage == 'qr';
    final category = slide.motif.isEmpty ? '' : l.categoryLabel(slide.motif.toLowerCase(), '');
    final ends = slide.endsAt?.toLocal();
    return PhysicalShape(
      clipper: const _TicketShape(340 - _stub),
      color: _paper,
      elevation: 18,
      shadowColor: _shadow,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _Logo(text: slide.logo, brand: slide.label, url: slide.logoUrl),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (slide.label.isNotEmpty)
                              Text(
                                slide.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(16, weight: FontWeight.w900, color: _ink, height: 1.2),
                              ),
                            if (category.isNotEmpty)
                              Row(
                                children: [
                                  AppIcon(OppIcons.byKey(slide.icon), size: 13, color: _muted, strokeWidth: 2.2),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.body(12.5, weight: FontWeight.w700, color: _muted, height: 1.3),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (slide.stamp.isNotEmpty)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(slide.stamp, maxLines: 1, style: AppTypography.display(54, color: _berry, height: 1)),
                    ),
                  if (ends != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const AppIcon(AppIcons.clock, size: 15, color: _muted, strokeWidth: 2.2),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            l.oppValidUntil(Fmt.dayMonth(ends, _lang(context))),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(12.5, weight: FontWeight.w800, color: _muted, height: 1.2),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          // Kullanım koçanı.
          Container(
            width: _stub,
            color: _berry,
            child: CustomPaint(
              painter: const _Perforation(color: Color(0x59FFFFFF)),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: _paper, shape: BoxShape.circle),
                      child: AppIcon(qr ? AppIcons.qr : AppIcons.tag, size: 24, color: _berry, strokeWidth: 2.1),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        qr ? l.oppTypeQr : l.oppTypeCode,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(12.5, weight: FontWeight.w800, color: _paper, height: 1.2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// İş ortağının logo karosu: logo görseli varsa o, yoksa ya da açılmazsa kısaltma (yoksa adın ilk harfleri).
class _Logo extends StatelessWidget {
  const _Logo({required this.text, required this.brand, this.url});

  final String text, brand;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final short = text.isNotEmpty ? text : context.upper(brand.length > 3 ? brand.substring(0, 3) : brand);
    final monogram = Text(
      short,
      maxLines: 1,
      style: AppTypography.body(12.5, weight: FontWeight.w900, color: _Voucher._berry, height: 1),
    );
    final image = url;
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFFFCE6F0), borderRadius: BorderRadius.circular(13)),
      child: image == null || image.isEmpty
          ? monogram
          : Padding(
              padding: const EdgeInsets.all(6),
              child: CachedNetworkImage(
                imageUrl: image,
                memCacheWidth: imageCacheWidth(context, width: 34),
                fit: BoxFit.contain,
                placeholder: (_, _) => monogram,
                errorWidget: (_, _, _) => monogram,
              ),
            ),
    );
  }
}

// ── Etkinlik ──────────────────────────────────────────────────────────────────────────────────────────────

/// Etkinlik bileti: solda koçan (haftanın günü, gün, ay), kesik çizgi ve çentikler; sağda kategori, saat, barkod.
class _Ticket extends StatelessWidget {
  const _Ticket({required this.slide});

  final StorySlide slide;

  static const size = Size(340, 176);
  static const _stub = 108.0;
  static const _green = Color(0xFF0E7A55);

  /// Etkinlik kategorisi (`kategoriKodu`) → ikon.
  static String _icon(String code) {
    final c = code.toUpperCase();
    if (c.contains('DOGA') || c.contains('YURUYUS') || c.contains('DAG')) return AppIcons.mountain;
    if (c.contains('KAMP')) return AppIcons.tent;
    if (c.contains('KONSER') || c.contains('MUZIK')) return AppIcons.music;
    if (c.contains('SPOR') || c.contains('TURNUVA')) return AppIcons.ball;
    if (c.contains('GEZI') || c.contains('TUR')) return AppIcons.bus;
    if (c.contains('ATOLYE') || c.contains('EGITIM') || c.contains('SEMINER')) return AppIcons.cap;
    if (c.contains('OYUN')) return AppIcons.game;
    return AppIcons.calendar;
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang(context);
    final at = slide.startsAt;
    final day = at == null ? slide.stamp : '${at.day}';
    final label = slide.label.isNotEmpty ? slide.label : context.l10n.storyTagEvent;
    return PhysicalShape(
      clipper: const _TicketShape(_stub),
      color: _paper,
      elevation: 18,
      shadowColor: _shadow,
      child: Row(
        children: [
          Container(
            width: _stub,
            color: _green,
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (at != null)
                  Text(context.upper(Fmt.weekdayShort(at, lang)), style: _caps(12, _paper)),
                Text(day, style: AppTypography.display(60, color: _paper, height: 1.05)),
                if (at != null) Text(Fmt.monthShort(at, lang), style: _caps(14, _paper)),
              ],
            ),
          ),
          Expanded(
            child: CustomPaint(
              painter: const _Perforation(),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Chip(icon: _icon(slide.motif), text: label, color: _green, fill: const Color(0xFFE3F5EA)),
                    const Spacer(),
                    if (at != null)
                      Row(
                        children: [
                          const AppIcon(AppIcons.clock, size: 18, color: _muted, strokeWidth: 2.2),
                          const SizedBox(width: 6),
                          Text(Fmt.time(at, lang), style: AppTypography.display(30, color: _ink, height: 1)),
                        ],
                      ),
                    const SizedBox(height: 12),
                    SizedBox(height: 22, width: double.infinity, child: CustomPaint(painter: _Barcode(slide.id))),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _caps(double size, Color color) =>
    AppTypography.body(size, weight: FontWeight.w900, color: color, height: 1.2).copyWith(letterSpacing: 1.6);

/// Yuvarlak köşeli bilet; koçan çizgisinin ([stub]) üstünde ve altında yarım daire çentik.
class _TicketShape extends CustomClipper<Path> {
  const _TicketShape(this.stub);

  final double stub;

  @override
  Path getClip(Size size) => Path.combine(
    PathOperation.difference,
    Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18))),
    Path()
      ..addOval(Rect.fromCircle(center: Offset(stub, 0), radius: 11))
      ..addOval(Rect.fromCircle(center: Offset(stub, size.height), radius: 11)),
  );

  @override
  bool shouldReclip(_TicketShape oldClipper) => oldClipper.stub != stub;
}

/// Koçanla gövde arasındaki kesik çizgi (çizildiği alanın sol kenarı).
class _Perforation extends CustomPainter {
  const _Perforation({this.color = _line});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var y = 16.0; y < size.height - 14; y += 9) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 4), paint);
    }
  }

  @override
  bool shouldRepaint(_Perforation oldDelegate) => oldDelegate.color != color;
}

/// Süs barkodu: çizgi kalınlıkları kimlikten (her bilette farklı, aynı bilette hep aynı).
class _Barcode extends CustomPainter {
  _Barcode(String seed) : _seed = seed.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x3fffffff);

  final int _seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _ink;
    var x = 0.0;
    var h = _seed;
    while (x < size.width) {
      h = (h * 1103515245 + 12345) & 0x7fffffff;
      final w = 1.0 + (h >> 8) % 3;
      canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      x += w + 2 + (h >> 12) % 3;
    }
  }

  @override
  bool shouldRepaint(_Barcode oldDelegate) => oldDelegate._seed != _seed;
}

/// İkonlu küçük etiket.
class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text, required this.color, required this.fill});

  final String icon, text;
  final Color color, fill;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 11, 5),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(10)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 16, color: color, strokeWidth: 2.2),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(13, weight: FontWeight.w800, color: color, height: 1.2),
          ),
        ),
      ],
    ),
  );
}

// ── Kurs ──────────────────────────────────────────────────────────────────────────────────────────────────

/// Ders kartı: dalın renginde başlık (ikon ve kurs adı), haftanın ders günleri, ders saati ve yaş aralığı.
class _Course extends StatelessWidget {
  const _Course({required this.slide});

  final StorySlide slide;

  static const size = Size(340, 214);

  /// Spor dalı (`sporDaliSlug`) → başlık rengi.
  static Color _color(String branch) => switch (branch) {
    'yuzme' => const Color(0xFF15819F),
    'tenis' || 'kort-tenisi' || 'masa-tenisi' => const Color(0xFF3F8A22),
    'gures' || 'judo' || 'karate' || 'taekwondo' => const Color(0xFFC63F24),
    'okculuk' => const Color(0xFFB56C00),
    'cimnastik' || 'jimnastik' => const Color(0xFFB72E6E),
    'basketbol' || 'voleybol' => const Color(0xFFD06A10),
    'satranc' => const Color(0xFF3B3858),
    _ => const Color(0xFFB56C00),
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = _lang(context);
    final color = _color(slide.motif);
    final label = slide.label.isNotEmpty ? slide.label : l.storyTagRegistration;
    // Canlıdaki dal anahtarı ikon tablosundakinden farklı olabilir: `cimnastik` → `jimnastik`, `tenis` → `tennis`.
    final icon = SvcIcons.of(switch (slide.motif) {
      'cimnastik' => 'jimnastik',
      'tenis' => 'tennis',
      final branch => branch,
    });
    final age = switch ((slide.minAge, slide.maxAge)) {
      (final min?, final max?) => l.eventAgeRange(min, max),
      (final min?, null) => l.eventAgeMin(min),
      _ => '',
    };
    return PhysicalModel(
      color: _paper,
      elevation: 18,
      shadowColor: _shadow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 74,
            color: color,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: _paper, shape: BoxShape.circle),
                  child: AppIcon(icon, size: 26, color: color, strokeWidth: 2.1),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(18, weight: FontWeight.w900, color: _paper, height: 1.15),
                  ),
                ),
                if (slide.free) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: _paper, borderRadius: BorderRadius.circular(10)),
                    child: Text(l.storyBadgeFree, style: AppTypography.body(12.5, weight: FontWeight.w900, color: color, height: 1.1)),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        _Day(
                          letter: context.upper(Fmt.weekdayShort(DateTime(2026, 1, 4 + d), lang)).substring(0, 1),
                          on: slide.weekdays.contains(d),
                          color: color,
                        ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      if (slide.stamp.isNotEmpty) ...[
                        const AppIcon(AppIcons.clock, size: 18, color: _muted, strokeWidth: 2.2),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            slide.manySlots ? l.storyLessonBetween(slide.stamp) : slide.stamp,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(17, weight: FontWeight.w900, color: _ink, height: 1.2),
                          ),
                        ),
                      ] else
                        const Spacer(),
                      if (age.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: const Color(0xFFF3F1F7), borderRadius: BorderRadius.circular(10)),
                          child: Text(age, style: AppTypography.body(13, weight: FontWeight.w800, color: _ink, height: 1.2)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Haftanın bir günü: ders varsa dalın renginde dolu, yoksa açık çerçeveli.
class _Day extends StatelessWidget {
  const _Day({required this.letter, required this.on, required this.color});

  final String letter;
  final bool on;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? color : _paper,
      shape: BoxShape.circle,
      border: on ? null : Border.all(color: _line, width: 2),
    ),
    child: Text(letter, style: AppTypography.body(14, weight: FontWeight.w900, color: on ? _paper : _muted, height: 1)),
  );
}

// ── Haber ve duyuru ───────────────────────────────────────────────────────────────────────────────────────

/// Metin satırı yerine geçen gri çubuk.
Widget _bar(double width, {double height = 9, Color color = _line}) => Container(
  width: width,
  height: height,
  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height / 2)),
);

/// Gazete kupürü: üstte "Haber" ve tarih, çift çizgi; fotoğraf alanı ve metin satırları.
class _Clipping extends StatelessWidget {
  const _Clipping({required this.slide});

  final StorySlide slide;

  static const size = Size(320, 224);

  static const _photo =
      '<svg viewBox="0 0 120 96" preserveAspectRatio="xMidYMid slice">'
      '<rect width="120" height="96" fill="#BFE9EF"/><circle cx="88" cy="28" r="12" fill="#F5C04A"/>'
      '<path d="M0 96V66l28-22 22 18 26-26 44 38v22z" fill="#3FB0C2"/>'
      '<path d="M0 96V78l34-14 30 16 22-10 34 12v14z" fill="#16758C"/></svg>';

  @override
  Widget build(BuildContext context) {
    final date = slide.publishedAt;
    return PhysicalModel(
      color: const Color(0xFFFFFDF8),
      elevation: 18,
      shadowColor: _shadow,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    context.l10n.storyTagNews,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.display(26, color: _ink, height: 1),
                  ),
                ),
                if (date != null) Text(Fmt.dayMonth(date, _lang(context)), style: _caps(11, _muted)),
              ],
            ),
            const SizedBox(height: 8),
            Container(height: 3, color: _ink),
            const SizedBox(height: 2),
            Container(height: 1, color: _ink),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: const SvgArt(_photo, width: 120, height: 96, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _bar(c.maxWidth, height: 12, color: const Color(0xFFCFCBD8)),
                          const SizedBox(height: 8),
                          _bar(c.maxWidth * .8, height: 12, color: const Color(0xFFCFCBD8)),
                          const SizedBox(height: 14),
                          for (final f in const [1.0, .92, 1.0, .64]) ...[_bar(c.maxWidth * f), const SizedBox(height: 7)],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _bar(double.infinity),
          ],
        ),
      ),
    );
  }
}

/// Duyuru: iğneyle tutturulmuş pano notu; megafon, "Duyuru", tarih ve metin satırları.
class _Notice extends StatelessWidget {
  const _Notice({required this.slide});

  final StorySlide slide;

  static const size = Size(300, 230);
  static const _purple = Color(0xFF6A1773);

  @override
  Widget build(BuildContext context) {
    final date = slide.publishedAt;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: PhysicalModel(
            color: const Color(0xFFFFF8E1),
            elevation: 18,
            shadowColor: _shadow,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 30, 22, 20),
              child: LayoutBuilder(
                builder: (context, c) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: _purple, shape: BoxShape.circle),
                          child: const AppIcon(AppIcons.megaphone, size: 26, color: _paper, strokeWidth: 2.1),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.l10n.storyTagAnnouncement,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.display(26, color: _ink, height: 1.05),
                              ),
                              if (date != null) Text(Fmt.dayMonth(date, _lang(context)), style: _caps(11, _muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    for (final f in const [1.0, .94, 1.0, .58]) ...[
                      _bar(c.maxWidth * f, color: const Color(0xFFEADFC0)),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        // İğne.
        Positioned(
          top: -9,
          left: size.width / 2 - 11,
          child: Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(center: Alignment(-.35, -.35), colors: [Color(0xFFFF8A8E), Color(0xFFD7263D)]),
              boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(1, 3))],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Yüklenmiş görsel ─────────────────────────────────────────────────────────────────────────────────────

/// Yüklenmiş görsel: beyaz çerçeveli eğik kart; yüklenirken ve açılmazsa [fallback].
class _Photo extends StatelessWidget {
  const _Photo({required this.url, required this.aspect, required this.clock, required this.fallback});

  final String url;
  final double aspect;
  final Animation<double> clock;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final width = math.min(c.maxWidth * .92, c.maxHeight * .88 * aspect);
      return Center(
        child: CachedNetworkImage(
          imageUrl: url,
          memCacheWidth: imageCacheWidth(context, width: width),
          fadeInDuration: const Duration(milliseconds: 200),
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
          imageBuilder: (_, image) => _Float(
            clock: clock,
            child: SizedBox(
              width: width,
              height: width / aspect,
              child: PhysicalModel(
                color: _paper,
                elevation: 18,
                shadowColor: _shadow,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image(image: image, fit: BoxFit.cover),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
