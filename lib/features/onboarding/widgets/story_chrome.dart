import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';

/// Üstteki 3 segmentli ilerleme çubuğu (4 px, 4 px aralık).
class StoryBars extends StatelessWidget {
  const StoryBars({super.key, required this.count, required this.index, required this.progress, required this.color, required this.track});

  final int count, index;
  final Animation<double> progress;
  final Color color, track;

  // Çubuklar çizim; ekran okuyucu yalnız sırayı duyar ("Hikâye 1 / 2") (WCAG 1.3.1).
  @override
  Widget build(BuildContext context) => Semantics(
        label: context.l10n.a11yOnbStoryPosition(index + 1, count),
        excludeSemantics: true,
        child: AnimatedBuilder(
          animation: progress,
          builder: (_, _) => Row(
            children: [
              for (var k = 0; k < count; k++) ...[
                if (k > 0) const SizedBox(width: 4),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: 4,
                      child: Stack(
                        children: [
                          Positioned.fill(child: ColoredBox(color: track)),
                          FractionallySizedBox(
                            widthFactor: k < index ? 1 : (k == index ? progress.value : 0),
                            child: ColoredBox(color: color),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}

/// Sol (120 px) geri, sağ ileri dokunma bölgeleri; 300 ms basılı tutunca duraklatır.
/// Klavyede Sekme ile odaklanır, Enter / Boşluk ile geçer; odakta [ring] renginde halka çizilir (WCAG 2.1.1, 2.4.7).
class StoryTapZones extends StatefulWidget {
  const StoryTapZones({super.key, required this.onPrev, required this.onNext, required this.onPause, required this.ring});

  final VoidCallback onPrev, onNext;
  final ValueChanged<bool> onPause;
  final Color ring;

  @override
  State<StoryTapZones> createState() => _StoryTapZonesState();
}

class _StoryTapZonesState extends State<StoryTapZones> {
  Timer? _hold;
  bool _held = false;

  void _down() {
    _held = false;
    _hold?.cancel();
    _hold = Timer(const Duration(milliseconds: 300), () {
      _held = true;
      widget.onPause(true);
    });
  }

  void _up(VoidCallback tap) {
    _hold?.cancel();
    if (_held) {
      _held = false;
      widget.onPause(false);
    } else {
      tap();
    }
  }

  void _cancel() {
    _hold?.cancel();
    if (_held) widget.onPause(false);
    _held = false;
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  Widget _zone(String label, VoidCallback tap) => Semantics(
        button: true,
        label: label,
        onTap: tap,
        child: _KeyZone(
          onActivate: tap,
          ring: widget.ring,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _down(),
            onPointerUp: (_) => _up(tap),
            onPointerCancel: (_) => _cancel(),
            child: const SizedBox.expand(),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Row(
      children: [
        SizedBox(width: 120, child: _zone(l.onbStoryPrev, widget.onPrev)),
        Expanded(child: _zone(l.onbStoryNext, widget.onNext)),
      ],
    );
  }
}

/// Dokunma bölgesinin klavye karşılığı: odaklanır, Enter / Boşluk [onActivate]'i çağırır, klavye odağında halka çizer.
class _KeyZone extends StatefulWidget {
  const _KeyZone({required this.onActivate, required this.ring, required this.child});

  final VoidCallback onActivate;
  final Color ring;
  final Widget child;

  @override
  State<_KeyZone> createState() => _KeyZoneState();
}

class _KeyZoneState extends State<_KeyZone> {
  bool _ring = false;

  @override
  Widget build(BuildContext context) {
    final i = context.interaction;
    return FocusableActionDetector(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onActivate();
          return null;
        }),
      },
      onShowFocusHighlight: (v) => setState(() => _ring = v),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: _ring ? Border.all(color: widget.ring, width: i.focusRingWidth) : null,
        ),
        child: widget.child,
      ),
    );
  }
}

/// "Duraklatıldı" çipi.
class PausedChip extends StatelessWidget {
  const PausedChip({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(14)),
        child: Text(context.l10n.onbStoryPaused, style: AppTypography.body(12, weight: FontWeight.w900, color: p.onChip)),
      ),
    );
  }
}
