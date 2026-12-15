import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_icon.dart';

/// Sitedeki hero sahneleri (S1): kulup · havuz · spor · buan; başka/null → genel sahne.
///
/// 520×560 birimlik sahne, `BoxFit.contain` ile sığdırılır (SVG "meet" gibi). Durağan parçalar tam kare SVG
/// katmanı; süzülen (`.flt`), akan (`.wav`) ve parıldayan (`.twk`) parçalar kendi [RepaintBoundary]'sinde,
/// karede yalnız dönüşümleri değişir. Renkler sabittir (açık/koyu temada aynı); yalnız hale ve yıldızlar
/// [accent] rengindedir. Dekoratiftir: ekran okuyucuya ve dokunuşa kapalı.
class HomeHeroScene extends StatelessWidget {
  const HomeHeroScene({
    super.key,
    required this.scene,
    required this.accent,
    required this.clock,
    required this.poolSlot,
    required this.schoolSlot,
  });

  /// 'kulup' | 'havuz' | 'spor' | 'buan'; başka değer ya da null → genel sahne (duyuru, kurs).
  final String? scene;

  /// Hale ve yıldız rengi (tasarımda sahneye göre #3FE0DA, #8DF0FF, #DCF96F, #FFB3E6).
  final Color accent;

  /// [period] boyunca 0..1 dönen saat; saniye = değer × [period]. "Hareketi azalt"ta 0'da durur.
  final Animation<double> clock;

  /// Havuz kartındaki seans yazısı ("07:00 · Serbest").
  final String poolSlot;

  /// Spor kartındaki ders yazısı ("Pzt · 17:00").
  final String schoolSlot;

  /// Tüm döngülerin (4,5 · 9 · 13 · 3 sn) ortak katı: saat başa dönünce sahne dikişsiz sürer.
  static const period = Duration(seconds: 234);

  @override
  Widget build(BuildContext context) {
    final layers = switch (scene) {
      'kulup' => _kulup(),
      'havuz' => _havuz(),
      'spor' => _spor(),
      'buan' => _buan(),
      _ => _generic(),
    };
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: FittedBox(
            child: SizedBox(
              width: 520,
              height: 560,
              child: Stack(fit: StackFit.expand, children: [SvgArt(_halo(accent)), ...layers]),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _kulup() => [
    const SvgArt(_kulupBack),
    _Float(
      clock: clock,
      child: const Stack(
        fit: StackFit.expand,
        children: [
          SvgArt(_kulupCoin),
          _SceneText('B', x: 112, y: 146, size: 46, color: Color(0xFF6E0B75), maxWidth: 80, middle: true),
        ],
      ),
    ),
    _Float(clock: clock, delay: 1.2, child: const SvgArt(_kulupTicket)),
  ];

  List<Widget> _havuz() => [
    const SvgArt(_havuzBack),
    // Kırpma havuzda sabit durur, dalga altında akar.
    Positioned(
      left: 26,
      top: 232,
      width: 468,
      height: 296,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(48),
        child: OverflowBox(
          alignment: Alignment.topRight,
          minWidth: _waveWidth,
          maxWidth: _waveWidth,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Wave(clock: clock, svg: _havuzWave1, seconds: 9),
              _Wave(clock: clock, svg: _havuzWave2, seconds: 13, reverse: true),
            ],
          ),
        ),
      ),
    ),
    SvgArt(_havuzLanes),
    _Float(clock: clock, child: const SvgArt(_havuzRing)),
    _Float(
      clock: clock,
      delay: 1.4,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const SvgArt(_havuzCard),
          _SceneText(poolSlot, x: 88, y: 96, size: 22, color: _ink, maxWidth: 166),
        ],
      ),
    ),
  ];

  List<Widget> _spor() => [
    const SvgArt(_sporBack),
    _Float(clock: clock, child: const SvgArt(_sporBall)),
    _Float(clock: clock, delay: .9, child: const SvgArt(_sporRacket)),
    _Float(
      clock: clock,
      delay: 1.6,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const SvgArt(_sporCard),
          _SceneText(schoolSlot, x: 48, y: 134, size: 28, color: _ink, maxWidth: 186),
        ],
      ),
    ),
  ];

  List<Widget> _buan() {
    final star = _star(accent);
    return [
      for (final (x, y, scale, delay) in _buanStars)
        _Twinkle(clock: clock, svg: star, center: Offset(x, y), scale: scale, delay: delay),
      const SvgArt(_buanCoins),
      const _SceneText("BU'AN", x: 118, y: 436, size: 26, color: Color(0xFF9A6200), maxWidth: 128, middle: true),
      _Float(
        clock: clock,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const SvgArt(_buanCard),
            // Yazı kartla birlikte döner: −7° (300, 260) çevresinde.
            Transform.rotate(
              angle: -7 * math.pi / 180,
              alignment: Alignment.topLeft,
              origin: const Offset(300, 260),
              child: const Stack(
                children: [_SceneText("BU'AN", x: 182, y: 216, size: 24, color: Color(0xFFAF79B3), maxWidth: 150)],
              ),
            ),
          ],
        ),
      ),
      _Float(clock: clock, delay: 1.1, child: const SvgArt(_buanGift)),
    ];
  }

  /// Duyuru/kurs: kulüp sahnesinin bileti büyütülüp ortada süzülür, iki yanında vurgu yıldızı.
  List<Widget> _generic() {
    final star = _star(accent);
    return [
      _Twinkle(clock: clock, svg: star, center: const Offset(104, 128), scale: 1.1, delay: 0),
      _Twinkle(clock: clock, svg: star, center: const Offset(426, 408), scale: .85, delay: 1.4),
      _Float(clock: clock, child: const SvgArt(_genericTicket)),
    ];
  }
}

/// Evre 0'da 0, yarım dönemde 1, dönem sonunda yine 0: CSS `ease-in-out` ile %0/%50/%100 anahtar kareleri.
/// [delay] evreyi kaydırır (evre = [seconds] − [delay]).
double heroBob(double seconds, double period, [double delay = 0]) {
  final f = (seconds - delay) % period / period;
  return f < .5 ? Curves.easeInOut.transform(f * 2) : 1 - Curves.easeInOut.transform(f * 2 - 1);
}

double _seconds(Animation<double> clock) => clock.value * HomeHeroScene.period.inMilliseconds / 1000;

/// `.flt`: katman 4,5 sn'de 14 birim yükselip iner.
class _Float extends StatelessWidget {
  const _Float({required this.clock, this.delay = 0, required this.child});

  final Animation<double> clock;
  final double delay;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clock,
    builder: (_, child) =>
        Transform.translate(offset: Offset(0, -14 * heroBob(_seconds(clock), 4.5, delay)), child: child),
    child: RepaintBoundary(child: child),
  );
}

/// `.wav`: dalga [seconds] sürede 130 birim (iki dalga boyu) sağa akar; [reverse] → geri.
class _Wave extends StatelessWidget {
  const _Wave({required this.clock, required this.svg, required this.seconds, this.reverse = false});

  final Animation<double> clock;
  final String svg;
  final double seconds;
  final bool reverse;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clock,
    builder: (_, child) {
      final f = _seconds(clock) % seconds / seconds;
      return Transform.translate(offset: Offset(130 * (reverse ? 1 - f : f), 0), child: child);
    },
    child: RepaintBoundary(child: SvgArt(svg)),
  );
}

/// `.twk`: yıldız kendi merkezinde 3 sn'de .55↔1 büyüyüp küçülür, saydamlığı .3↔1.
class _Twinkle extends StatelessWidget {
  const _Twinkle({
    required this.clock,
    required this.svg,
    required this.center,
    required this.scale,
    required this.delay,
  });

  final Animation<double> clock;
  final String svg;
  final Offset center;
  final double scale, delay;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
    rect: Rect.fromCircle(center: center, radius: 15 * scale),
    child: AnimatedBuilder(
      animation: clock,
      builder: (_, child) {
        final v = heroBob(_seconds(clock), 3, delay);
        return Opacity(
          opacity: .3 + .7 * v,
          child: Transform.scale(scale: .55 + .45 * v, child: child),
        );
      },
      child: RepaintBoundary(child: SvgArt(svg)),
    ),
  );
}

/// SVG `<text>` yerine Flutter yazısı: taban çizgisi kaynaktaki ([x], [y]) noktasında; [middle] →
/// `text-anchor="middle"`. [maxWidth]'e sığmayan yazı taban çizgisi yerinde kalarak küçülür.
class _SceneText extends StatelessWidget {
  const _SceneText(
    this.text, {
    required this.x,
    required this.y,
    required this.size,
    required this.color,
    required this.maxWidth,
    this.middle = false,
  });

  final String text;
  final double x, y, size, maxWidth;
  final Color color;
  final bool middle;

  @override
  Widget build(BuildContext context) {
    // Taban çizgisi kutunun tam ortasında: küçülme orta noktaya göre olduğundan çizgi kaymaz.
    final half = size * 1.5;
    return Positioned(
      left: middle ? x - maxWidth / 2 : x,
      top: y - half,
      width: maxWidth,
      height: half * 2,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: middle ? Alignment.center : Alignment.centerLeft,
        child: SizedBox(
          height: half * 2,
          child: Baseline(
            baseline: half,
            baselineType: TextBaseline.alphabetic,
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              style: AppTypography.display(size, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

const _ink = Color(0xFF1E1B2E);

const _open = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 520 560">';

/// Her sahnenin ardındaki hale: dolu daire ve kesik çizgili halka.
String _halo(Color c) =>
    '$_open<circle cx="262" cy="258" r="218" fill="${c.hex}" fill-opacity="${(.13 * c.a).toStringAsFixed(3)}"/>'
    '<circle cx="262" cy="258" r="218" fill="none" stroke="${c.hex}" '
    'stroke-opacity="${(.3 * c.a).toStringAsFixed(3)}" stroke-width="2" stroke-dasharray="5 15"/></svg>';

/// Dört köşeli parıltı; kendi 30×30 kutusunda (merkez 0,0).
String _star(Color c) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-15 -15 30 30">'
    '<path d="M0 -15 4.5 -4.5 15 0 4.5 4.5 0 15 -4.5 4.5 -15 0 -4.5 -4.5Z" fill="${c.hex}" '
    'fill-opacity="${c.svgOpacity}"/></svg>';

// ── Kulüp ────────────────────────────────────────────────────────────────────────────────────────────────

const _kulupBack =
    '$_open<defs>'
    '<linearGradient id="kulup-phone" x1="0" y1="0" x2="1" y2="1">'
    '<stop offset="0" stop-color="#2BB3C0"/><stop offset="1" stop-color="#8CC63F"/></linearGradient>'
    '<linearGradient id="kulup-peak" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="#A8E6CF"/><stop offset="1" stop-color="#8CC63F"/></linearGradient></defs>'
    '<path d="M24 520 118 360l42 54 28-34 96 140z" fill="url(#kulup-peak)" opacity="0.9"/>'
    '<path d="M118 360l-22 36c11-6 19 6 30 0 8-5 14 6 22 3z" fill="#FFFFFF"/>'
    '<g transform="rotate(-5 338 276)">'
    '<rect x="214" y="34" width="252" height="474" rx="42" fill="#14121F"/>'
    '<rect x="226" y="46" width="228" height="450" rx="32" fill="#FAF8F3"/>'
    '<rect x="312" y="58" width="56" height="7" rx="4" fill="#E0DDDB"/>'
    '<rect x="240" y="80" width="200" height="104" rx="22" fill="url(#kulup-phone)"/>'
    '<rect x="240" y="198" width="148" height="12" rx="6" fill="#F4F4F5"/>'
    '<rect x="240" y="218" width="98" height="12" rx="6" fill="#F4F4F5"/>'
    '<rect x="240" y="246" width="94" height="78" rx="18" fill="#7FB3C0"/>'
    '<rect x="346" y="246" width="94" height="78" rx="18" fill="#A8E6CF"/>'
    '<rect x="240" y="332" width="94" height="78" rx="18" fill="#FCE5B2"/>'
    '<rect x="346" y="332" width="94" height="78" rx="18" fill="#E0609A"/>'
    '<rect x="240" y="428" width="200" height="46" rx="23" fill="#F5A800"/></g></svg>';

const _kulupCoin =
    '$_open<defs><radialGradient id="kulup-coin" cx="35%" cy="30%" r="80%"><stop offset="0" stop-color="#FFE48A"/>'
    '<stop offset=".55" stop-color="#F5A800"/><stop offset="1" stop-color="#9A6200"/></radialGradient></defs>'
    '<ellipse cx="112" cy="196" rx="48" ry="11" fill="#000000" fill-opacity="0.18"/>'
    '<circle cx="112" cy="128" r="58" fill="url(#kulup-coin)"/>'
    '<circle cx="112" cy="128" r="44" fill="none" stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="4"/></svg>';

/// Beyaz bilet (kulüp ve genel sahne): kâğıt, kesik çizgi, satırlar ve karekod karesi.
const _ticketPaper =
    '<path d="M26 352a12 12 0 0 1 12-12h160a12 12 0 0 1 12 12v22a14 14 0 0 0 0 28v22a12 12 0 0 1-12 12H38'
    'a12 12 0 0 1-12-12v-22a14 14 0 0 0 0-28z" fill="#FFFFFF"/>';
const _ticketDash = 'fill="none" stroke="#E0DDDB" stroke-width="2" stroke-dasharray="7 7"';
const _ticketMarks =
    '<rect x="44" y="366" width="76" height="12" rx="6" fill="#2BB3C0"/>'
    '<rect x="44" y="388" width="94" height="9" rx="4.5" fill="#E0DDDB"/>'
    '<rect x="44" y="406" width="58" height="9" rx="4.5" fill="#E0DDDB"/>'
    '<rect x="170" y="378" width="30" height="30" rx="4" fill="#14121F"/>';

const _kulupTicket =
    '$_open<g transform="rotate(-11 118 400)">'
    '$_ticketPaper<path d="M156 344v112" $_ticketDash/>$_ticketMarks</g></svg>';

/// Bilet 1,6 kat, merkezi (118, 390) sahnenin ortasına; büyüyünce göze batmasın diye kesik çizgi kâğıtta biter.
const _genericTicket =
    '$_open<g transform="translate(260 270) scale(1.6) translate(-118 -390)"><g transform="rotate(-11 118 400)">'
    '$_ticketPaper<path d="M156 344v92" $_ticketDash/>$_ticketMarks</g></g></svg>';

// ── Havuz ────────────────────────────────────────────────────────────────────────────────────────────────

const _havuzBack =
    '$_open<defs><linearGradient id="havuz-water" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="#2FC4DD"/><stop offset="1" stop-color="#0B5C78"/></linearGradient></defs>'
    '<rect x="14" y="220" width="492" height="320" rx="58" fill="#FFFFFF" opacity="0.92"/>'
    '<rect x="26" y="232" width="468" height="296" rx="48" fill="url(#havuz-water)"/></svg>';

/// Dalga katmanı havuzdan 130 birim (akış payı) geniş: x −104..494, y 232..528 (havuzun sağına hizalı).
const _waveWidth = 598.0;
const _waveOpen = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-104 232 598 296">';
const _waveRun =
    't 65 0 t 65 0 t 65 0 t 65 0 t 65 0 t 65 0 t 65 0 t 65 0 '
    't 65 0 t 65 0 t 65 0 t 65 0 t 65 0 t 65 0 t 65 0 t 65 0 V 560 H -260 Z';
const _havuzWave1 =
    '$_waveOpen<path d="M-260 268 q 32.5 -20 65 0 $_waveRun" fill="#FFFFFF" fill-opacity="0.26"/></svg>';
const _havuzWave2 =
    '$_waveOpen<path d="M-260 286 q 32.5 -14 65 0 $_waveRun" fill="#FFFFFF" fill-opacity="0.16"/></svg>';

/// Kulvar ipleri ve şamandıralar (pembe/beyaz sırayla; orta ip beyazla başlar).
final _havuzLanes = () {
  final b = StringBuffer(_open);
  for (final (row, y) in [338, 402, 466].indexed) {
    b.write('<path d="M40 ${y}h440" stroke="#0B5C78" stroke-opacity="0.35" stroke-width="3"/>');
    for (var i = 0; i < 16; i++) {
      final fill = (i + row).isEven ? '#E0609A' : '#FFFFFF';
      b.write('<circle cx="${54 + 26 * i}" cy="$y" r="8" fill="$fill" opacity="0.9"/>');
    }
  }
  return (b..write('</svg>')).toString();
}();

const _havuzRing =
    '$_open<ellipse cx="368" cy="238" rx="66" ry="14" fill="#000000" fill-opacity="0.16"/>'
    '<circle cx="368" cy="172" r="66" fill="#E0609A"/><circle cx="368" cy="172" r="38" fill="#FFFFFF"/>'
    '<path d="M368 106v30M368 208v30M302 172h30M404 172h30" stroke="#FFFFFF" stroke-width="16"/></svg>';

const _havuzCard =
    '$_open<rect x="24" y="48" width="244" height="142" rx="26" fill="#FFFFFF"/>'
    '<circle cx="60" cy="88" r="18" fill="#E1F4F6"/>'
    '<path d="M60 78v11l7 5" stroke="#1D7881" stroke-width="3.5" stroke-linecap="round" fill="none"/>'
    '<rect x="44" y="120" width="152" height="10" rx="5" fill="#F4F4F5"/>'
    '<rect x="44" y="142" width="98" height="10" rx="5" fill="#F4F4F5"/>'
    '<rect x="44" y="162" width="88" height="14" rx="7" fill="#1FA463"/>'
    '<circle cx="230" cy="162" r="15" fill="#8DF0FF"/></svg>';

// ── Spor ─────────────────────────────────────────────────────────────────────────────────────────────────

const _sporBack =
    '$_open<defs><linearGradient id="spor-pitch" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="#7CB342"/><stop offset="1" stop-color="#2F5D1A"/></linearGradient></defs>'
    '<path d="M36 540 150 312h220l114 228z" fill="url(#spor-pitch)"/>'
    '<g stroke="#FFFFFF" stroke-opacity="0.6" stroke-width="3" fill="none"><path d="M98 432h324"/>'
    '<ellipse cx="260" cy="432" rx="66" ry="24"/><path d="M196 312h128l12 36H184z"/>'
    '<path d="M60 496h400" stroke-opacity="0.28"/></g></svg>';

const _sporBall =
    '$_open<g transform="translate(-12 42)">'
    '<ellipse cx="156" cy="330" rx="46" ry="11" fill="#000000" fill-opacity="0.22"/>'
    '<defs><clipPath id="spor-ball-c"><circle cx="156" cy="262" r="54"/></clipPath>'
    '<radialGradient id="spor-ball-g" cx="38%" cy="32%" r="75%"><stop offset="0" stop-color="#FFFFFF"/>'
    '<stop offset=".7" stop-color="#F1F0F4"/><stop offset="1" stop-color="#C9C7D2"/></radialGradient></defs>'
    '<circle cx="156" cy="262" r="54" fill="url(#spor-ball-g)"/>'
    '<g clip-path="url(#spor-ball-c)">'
    '<path d="M156.0 244.7L156.0 231.8 M172.4 256.7L184.8 252.7 M166.2 276.0L173.8 286.5 M145.8 276.0L138.2 286.5 '
    'M139.6 256.7L127.2 252.7 M173.5 219.1L191.4 232.1 M145.2 198.5L137.0 187.2 M166.8 198.5L175.0 187.2 '
    'M202.2 265.3L195.4 286.5 M213.0 232.1L221.2 220.8 M219.7 252.7L233.0 257.0 M167.1 307.0L144.9 307.0 '
    'M202.0 307.0L215.3 311.3 M184.6 319.7L184.6 333.7 M116.6 286.5L109.8 265.3 M127.4 319.7L127.4 333.7 '
    'M110.0 307.0L96.7 311.3 M120.6 232.1L138.5 219.1 M92.3 252.7L79.0 257.0 M99.0 232.1L90.8 220.8" '
    'stroke="#14121F" stroke-opacity=".55" stroke-width="3.5" stroke-linecap="round" fill="none"/>'
    '<path d="M156.0 244.7 L172.4 256.7 L166.2 276.0 L145.8 276.0 L139.6 256.7Z '
    'M156.0 231.8 L138.5 219.1 L145.2 198.5 L166.8 198.5 L173.5 219.1Z '
    'M184.8 252.7 L191.4 232.1 L213.0 232.1 L219.7 252.7 L202.2 265.3Z '
    'M173.8 286.5 L195.4 286.5 L202.0 307.0 L184.6 319.7 L167.1 307.0Z '
    'M138.2 286.5 L144.9 307.0 L127.4 319.7 L110.0 307.0 L116.6 286.5Z '
    'M127.2 252.7 L109.8 265.3 L92.3 252.7 L99.0 232.1 L120.6 232.1Z" '
    'fill="#14121F" stroke="#14121F" stroke-width="2.5" stroke-linejoin="round"/>'
    '<ellipse cx="135.5" cy="239.3" rx="11.9" ry="6.5" transform="rotate(-35 135.5 239.3)" fill="#FFFFFF" '
    'fill-opacity=".55"/></g>'
    '<circle cx="156" cy="262" r="54" fill="none" stroke="#14121F" stroke-width="5"/></g></svg>';

const _sporRacket =
    '$_open<defs><clipPath id="spor-strings"><ellipse cx="398" cy="156" rx="46" ry="58"/></clipPath></defs>'
    '<g transform="rotate(22 398 240)">'
    '<rect x="389" y="206" width="18" height="118" rx="9" fill="#FCE5B2"/>'
    '<rect x="385" y="300" width="26" height="30" rx="8" fill="#14121F" opacity="0.7"/>'
    '<ellipse cx="398" cy="156" rx="46" ry="58" fill="#2BB3C0" fill-opacity="0.3"/>'
    '<g clip-path="url(#spor-strings)" stroke="#FFFFFF" stroke-opacity="0.7" stroke-width="2" fill="none">'
    '<path d="M368 98v116M383 98v116M398 98v116M413 98v116M428 98v116"/>'
    '<path d="M350 118h96M350 138h96M350 158h96M350 178h96M350 198h96"/></g>'
    '<ellipse cx="398" cy="156" rx="46" ry="58" fill="none" stroke="#FFFFFF" stroke-width="12"/></g></svg>';

const _sporCard =
    '$_open<rect x="26" y="56" width="224" height="148" rx="26" fill="#FFFFFF"/>'
    '<rect x="48" y="80" width="76" height="16" rx="8" fill="#DCF96F"/>'
    '<rect x="48" y="150" width="142" height="10" rx="5" fill="#F4F4F5"/>'
    '<rect x="48" y="172" width="106" height="14" rx="7" fill="#8CC63F"/></svg>';

// ── BU'AN ────────────────────────────────────────────────────────────────────────────────────────────────

/// Yıldızlar: (x, y, ölçek, gecikme sn).
const _buanStars = [
  (66.0, 126.0, 1.2, 0.0),
  (480.0, 96.0, .8, .5),
  (492.0, 348.0, 1.0, 1.0),
  (52.0, 306.0, .7, 1.6),
  (262.0, 70.0, .9, 2.2),
  (252.0, 512.0, .75, 2.8),
];

const _buanCoins =
    '$_open<g fill="#F5A800" stroke="#9A6200" stroke-width="3"><ellipse cx="118" cy="474" rx="72" ry="24"/>'
    '<ellipse cx="118" cy="450" rx="72" ry="24"/><ellipse cx="118" cy="426" rx="72" ry="24"/></g></svg>';

const _buanCard =
    '$_open<defs><linearGradient id="buan-card" x1="0" y1="0" x2="1" y2="1">'
    '<stop offset="0" stop-color="#8F2D97"/><stop offset="1" stop-color="#48074D"/></linearGradient></defs>'
    '<g transform="rotate(-7 300 260)">'
    '<rect x="152" y="166" width="296" height="188" rx="30" fill="url(#buan-card)"/>'
    '<rect x="152" y="166" width="296" height="188" rx="30" fill="none" stroke="#AF79B3" stroke-opacity="0.55" '
    'stroke-width="2"/>'
    '<rect x="182" y="246" width="164" height="42" rx="21" fill="#FFFFFF"/>'
    '<rect x="182" y="308" width="114" height="12" rx="6" fill="#FFFFFF" fill-opacity="0.3"/>'
    '<circle cx="406" cy="208" r="23" fill="#F5A800"/>'
    '<circle cx="380" cy="208" r="23" fill="#E0609A" fill-opacity="0.85"/></g></svg>';

const _buanGift =
    '$_open<rect x="330" y="416" width="134" height="104" rx="16" fill="#E0609A"/>'
    '<rect x="316" y="392" width="162" height="38" rx="14" fill="#E0609A"/>'
    '<path d="M397 392v128" stroke="#FFFFFF" stroke-width="16"/>'
    '<path d="M397 392c-26 0-44-10-44-24s26-16 44 24c18-40 44-38 44-24s-18 24-44 24z" fill="#FFFFFF"/></svg>';
