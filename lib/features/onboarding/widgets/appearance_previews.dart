import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Görünüm tercihindeki iki küçük telefonun ortak saati: 7 sn'lik döngü. Cihazda "hareketi azalt" ya da Ayarlar'da
/// "Hareketleri azalt" açıksa durur, ilk kare çizilir (WCAG 2.2.2, 2.3.3). Kolay Mod uygulamadaki hareketi kapatır ama
/// bu ekran Normal görünümü tanıtır: Kolay Moddaki kişi Ayarlar'dan açtığında da Normal önizleme oynar.
class LookPreviewClock extends StatefulWidget {
  const LookPreviewClock({super.key, required this.builder});

  final Widget Function(BuildContext context, Animation<double> t) builder;

  @override
  State<LookPreviewClock> createState() => _LookPreviewClockState();
}

class _LookPreviewClockState extends State<LookPreviewClock> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 7));

  /// Ayarla durdurulmuş (ilk kare) / kişi durdurmuş (olduğu karede kalır).
  bool _stopped = false, _paused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stopped =
        MediaQueryData.fromView(View.of(context)).disableAnimations || (Provider.of<UiPrefsController?>(context)?.reduceMotion ?? false);
    _apply();
  }

  void _apply() {
    if (_stopped) {
      _c
        ..stop()
        ..value = 0;
    } else if (_paused) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_stopped) return widget.builder(context, _c);
    final p = context.palette;
    final l = context.l10n;
    // 5 sn'den uzun kendiliğinden süren hareket durdurulabilir olmalı (WCAG 2.2.2).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.builder(context, _c),
        Align(
          alignment: Alignment.centerRight,
          child: AppIconButton(
            icon: _paused ? AppIcons.play : AppIcons.pause,
            semanticLabel: _paused ? l.a11yPreviewPlay : l.a11yPreviewPause,
            color: p.mut,
            iconSize: 20,
            onPressed: () => setState(() {
              _paused = !_paused;
              _apply();
            }),
          ),
        ),
      ],
    );
  }
}

/// Küçük telefonun çizim boyutu; görünüm [FittedBox] ile sütuna sığdırır.
abstract final class LookPhone {
  static const width = 150.0;
  static const height = 264.0;
  static const radius = 26.0;
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child, this.padding = const EdgeInsets.all(8)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: LookPhone.width,
        height: LookPhone.height,
        decoration: BoxDecoration(
          color: p.bg,
          borderRadius: BorderRadius.circular(LookPhone.radius),
          border: Border.all(color: p.isDark ? p.sf2 : p.ink, width: 5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LookPhone.radius - 5),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Normal görünüm: hikâye halkaları döner, kartlar kayar, BU'AN rozeti zıplar; yazılar küçük.
class NormalLookPhone extends StatelessWidget {
  const NormalLookPhone({super.key, required this.t});

  final Animation<double> t;

  /// Kayan kartın konumu (0, 1, 2): her kart bir süre durur, sonra yana kayar (web tasarımıyla aynı ritim).
  static double carousel(double v) {
    double ease(double a, double b) => Curves.easeInOut.transform(((v - a) / (b - a)).clamp(0, 1));
    if (v < .26) return 0;
    if (v < .33) return ease(.26, .33);
    if (v < .59) return 1;
    if (v < .66) return 1 + ease(.59, .66);
    if (v < .92) return 2;
    return 2 - 2 * ease(.92, 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final slides = [
      (ApiConfig.isLive ? l.onbPinDiscountLive : l.onbPinDiscount, p.tile1),
      (l.onbPinConcert, p.tealB),
      (l.onbPinCamp, p.cta),
    ];
    final rings = [
      ([p.tile1, p.cta, p.tealB, p.grn, p.tile1], p.tile1, 1.0),
      ([p.tealB, p.grn, p.cta, p.tealB], p.tile2, .8),
      ([p.cta, p.tile1, p.pur, p.cta], p.tile6, 1.2),
      ([p.grn, p.tealB, p.tile1, p.grn], p.tile3, .7),
    ];
    Widget bar(double w, double h, Color c) => Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(h / 2)));
    return _Frame(
      child: AnimatedBuilder(
        animation: t,
        builder: (context, _) {
          final v = t.value;
          final pos = carousel(v);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 14,
                child: Row(
                  children: [
                    bar(56, 7, p.ink),
                    const Spacer(),
                    Transform.translate(
                      offset: Offset(0, -3 * (math.sin(v * math.pi * 8) + 1) / 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: p.buanFill, borderRadius: BorderRadius.circular(8)),
                        child: Text('1.250', style: AppTypography.number(8, color: p.onBuan)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  for (final r in rings) ...[
                    _Ring(colors: r.$1, fill: r.$2, angle: v * math.pi * 4 * r.$3),
                    const SizedBox(width: 7),
                  ],
                ],
              ),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 54,
                  child: LayoutBuilder(
                    builder: (context, c) => Stack(
                      children: [
                        for (var i = 0; i < slides.length; i++)
                          Positioned(
                            left: (i - pos) * c.maxWidth,
                            width: c.maxWidth,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              color: slides[i].$2,
                              alignment: Alignment.bottomLeft,
                              padding: const EdgeInsets.fromLTRB(8, 0, 8, 7),
                              child: Text(slides[i].$1, maxLines: 1, style: AppTypography.display(13, color: p.onTile)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < slides.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: bar(i == pos.round() % slides.length ? 12 : 4, 4, i == pos.round() % slides.length ? p.cta : p.line),
                    ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  for (final c in [p.tile6, p.tile4, p.tile5, p.tile2])
                    Expanded(
                      child: Column(
                        children: [
                          Container(width: 26, height: 26, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8))),
                          const SizedBox(height: 4),
                          bar(20, 4, p.borderStrong),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(width: 26, height: 26, decoration: BoxDecoration(color: p.tile2, borderRadius: BorderRadius.circular(7))),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [bar(70, 5, p.ink), const SizedBox(height: 4), bar(46, 4, p.borderStrong)],
                  ),
                ],
              ),
              const Spacer(),
              Container(
                height: 24,
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [for (var i = 0; i < 5; i++) Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: i == 0 ? p.teal : p.borderStrong))],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.colors, required this.fill, required this.angle});

  final List<Color> colors;
  final Color fill;
  final double angle;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 24,
        height: 24,
        child: Stack(
          children: [
            Positioned.fill(
              child: Transform.rotate(
                angle: angle,
                child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: colors))),
              ),
            ),
            Positioned.fill(
              child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: Border.all(color: context.palette.bg, width: 2)),
              ),
            ),
          ],
        ),
      );
}

/// Kolay görünüm: büyük selam, Keşfet'teki 5 büyük kısayol (aynı sıra ve renk), kıpırtı yok. Yalnız dokunuş ipucu (parmak halkası) oynar.
class EasyLookPhone extends StatelessWidget {
  const EasyLookPhone({super.key, required this.t});

  final Animation<double> t;

  /// Döngü içindeki dokunuş anı (0–1, döngü başına iki dokunuş): kart basılır, halka açılıp kaybolur.
  static double pressScale(double phase) {
    if (phase >= .62 && phase < .70) return 1 - .06 * ((phase - .62) / .08);
    if (phase >= .70 && phase < .84) return .94 + .06 * ((phase - .70) / .14);
    return 1;
  }

  static (double opacity, double scale) ripple(double phase) {
    if (phase >= .58 && phase < .66) {
      final k = (phase - .58) / .08;
      return (.85 * k, 1.6 - .6 * k);
    }
    if (phase >= .66 && phase < .74) return (.85, 1 - .2 * ((phase - .66) / .08));
    if (phase >= .74 && phase < .86) {
      final k = (phase - .74) / .12;
      return (.85 * (1 - k), .8 + k);
    }
    return (0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final rows = [
      (AppIcons.pool, l.homeEasyPools, p.tile4),
      (AppIcons.ball, l.homeShortcutSportsSchools, p.tile6),
      (AppIcons.tennis, l.homeShortcutTennis, p.tile5),
      (AppIcons.calendar, l.homeEasyEvents, p.tile3),
      (AppIcons.tag, l.homeEasyDeals, p.tile1),
    ];
    return _Frame(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: AnimatedBuilder(
        animation: t,
        builder: (context, _) {
          final phase = (t.value * 2) % 1;
          final (op, sc) = ripple(phase);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.onbLookPreviewHello, maxLines: 1, style: AppTypography.display(17, color: p.teal, height: 1.15)),
              const SizedBox(height: 8),
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const SizedBox(height: 5),
                Transform.scale(
                  scale: i == 2 ? pressScale(phase) : 1,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(color: rows[i].$3, borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        AppIcon(rows[i].$1, size: 16, color: p.onTile, strokeWidth: 2.4),
                        const SizedBox(width: 7),
                        // Dar telefonda uzun ad ("Spor Okulları") bölünmez, biraz küçülür.
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              rows[i].$2,
                              maxLines: 1,
                              softWrap: false,
                              style: AppTypography.body(12, weight: FontWeight.w900, color: p.onTile),
                            ),
                          ),
                        ),
                        if (i == 2)
                          Opacity(
                            opacity: op,
                            child: Transform.scale(
                              scale: sc,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: p.teal.withValues(alpha: .35),
                                  border: Border.all(color: p.teal, width: 2),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Container(
                height: 34,
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                child: Row(
                  children: [
                    for (final (label, color) in [(l.tabExplore, p.teal), (l.tabCard, p.ink), (l.tabProfile, p.ink)])
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          textAlign: TextAlign.center,
                          style: AppTypography.body(9, weight: FontWeight.w900, color: color),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
