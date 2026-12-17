part of 'game_result_panel.dart';

/// Sonuç madalyası (dekoratif; anlamı başlık taşır). Kazandıysa: yumuşak sarı halkalar içinde altın disk ve kupa,
/// çevresinde küçük yıldızlar, girişte bir kez dışa yayılan ışık halkası. Kaybettiyse: sakin halka içinde maskot
/// (ya da [icon]). "Hareketi azalt"ta hepsi hareketsiz.
class _Medal extends StatelessWidget {
  const _Medal({required this.success, this.icon});

  final bool success;
  final String? icon;

  static const _size = 128.0;
  static const _disc = 88.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduce = context.reduceMotion;
    final icon = this.icon;
    final halo = success ? p.yelS : p.sf2;
    final Widget face = switch ((success, icon)) {
      (_, final String i) => AppIcon(i, size: 40, color: success ? p.onCta : p.mut, strokeWidth: 2.4),
      (true, null) => AppIcon(AppIcons.trophy, size: 42, color: p.onCta, strokeWidth: 2.2),
      (false, null) => const Mascot(mood: MascotMood.surprised, size: 70),
    };
    final disc = Container(
      width: _disc,
      height: _disc,
      decoration: BoxDecoration(
        color: success ? p.cta : p.sf,
        shape: BoxShape.circle,
        border: Border.all(color: success ? p.ctaShadow : p.line, width: success ? 3 : 1.5),
        boxShadow: success
            ? [BoxShadow(color: p.ctaShadow.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6))]
            : GameSurface.softShadow(p),
      ),
      alignment: Alignment.center,
      child: face,
    );
    return ExcludeSemantics(
      child: Center(
        child: SizedBox(
          width: _size,
          height: _size,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Container(
                width: _size,
                height: _size,
                decoration: BoxDecoration(color: halo.withValues(alpha: .55), shape: BoxShape.circle),
              ),
              Container(
                width: _size - 20,
                height: _size - 20,
                decoration: BoxDecoration(color: halo, shape: BoxShape.circle),
              ),
              if (success && !reduce) const _Burst(size: _size),
              GamePopIn(from: .6, duration: const Duration(milliseconds: 420), child: disc),
              if (success) ...[
                _Sparkle(left: 4, top: 10, size: 18, color: p.tealB, delay: 260),
                _Sparkle(right: 2, top: 30, size: 13, color: p.pink, delay: 340),
                _Sparkle(left: 14, bottom: 6, size: 11, color: p.grn, delay: 420),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Madalyanın köşesindeki küçük yıldız: gecikmeyle belirir.
class _Sparkle extends StatelessWidget {
  const _Sparkle({
    this.left,
    this.top,
    this.right,
    this.bottom,
    required this.size,
    required this.color,
    required this.delay,
  });

  final double? left, top, right, bottom;
  final double size;
  final Color color;
  final int delay;

  @override
  Widget build(BuildContext context) => Positioned(
    left: left,
    top: top,
    right: right,
    bottom: bottom,
    child: GamePopIn(
      delay: Duration(milliseconds: delay),
      from: .3,
      child: AppIcon(AppIcons.sparkle, size: size, color: color, strokeWidth: 2),
    ),
  );
}

/// Kazanınca bir kez madalyadan dışa yayılan, sönerek kaybolan ışık halkası (döngü yok).
class _Burst extends StatefulWidget {
  const _Burst({required this.size});

  final double size;

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.palette.cta;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_c.value);
          if (_c.isCompleted) return const SizedBox.shrink();
          return Transform.scale(
            scale: .7 + .5 * t,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: .5 * (1 - t)), width: 3),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Madalyanın altındaki vurgu hapı ("Yeni rekor!"): sarı yumuşak zemin, yıldız ikonu, kalın yazı.
class _HighlightPill extends StatelessWidget {
  const _HighlightPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: p.yelS,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: p.cta),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: AppIcon(AppIcons.sparkle, size: 16, color: p.accentText, strokeWidth: 2.2)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
