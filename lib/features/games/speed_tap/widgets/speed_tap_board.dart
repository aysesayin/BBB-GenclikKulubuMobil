import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/speed_tap_view_model.dart';

/// 5×5 sayı ızgarası: verilen alana sığan en büyük kare. Geri sayımda karolar boş (sayılar ezberlenmesin) ve üstte
/// büyük 3-2-1; oyunda sayılar, biten karo sönük + ✓, yanlış dokunulan karo kısa süre kırmızı. Her yanlışta sallanır.
class SpeedTapBoard extends StatelessWidget {
  const SpeedTapBoard({super.key, required this.vm, required this.onTap});

  final SpeedTapViewModel vm;
  final ValueChanged<int> onTap;

  /// İki karo arası boşluk: kenarın %2,5'i, 6–10 px.
  static double gapFor(double side) => (side * .025).clamp(6.0, 10.0);

  /// Kenarı [side] olan ızgarada bir karonun kenarı.
  static double tileFor(double side) =>
      (side - gapFor(side) * (SpeedTapViewModel.columns - 1)) / SpeedTapViewModel.columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final side = math.min(c.maxWidth, c.maxHeight);
      final gap = gapFor(side);
      final tile = tileFor(side);
      final counting = vm.phase == SpeedTapPhase.countdown;
      const cols = SpeedTapViewModel.columns;
      final grid = Column(
        children: [
          for (var r = 0; r < cols; r++) ...[
            if (r > 0) SizedBox(height: gap),
            Row(
              children: [
                for (var k = 0; k < cols; k++) ...[
                  if (k > 0) SizedBox(width: gap),
                  SizedBox.square(
                    dimension: tile,
                    child: counting
                        ? _blankTile()
                        : _NumberTile(number: vm.board[r * cols + k], vm: vm, size: tile, onTap: onTap),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox.square(
          dimension: side,
          child: GameShake(
            trigger: vm.mistakes,
            child: Stack(
              children: [
                if (counting) ExcludeSemantics(child: grid) else grid,
                if (counting)
                  Positioned.fill(
                    child: _Countdown(value: vm.countdown, side: side),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  static Widget _blankTile() => const GameSurface(tone: GameSurfaceTone.muted, child: SizedBox.expand());
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({required this.number, required this.vm, required this.size, required this.onTap});

  final int number;
  final SpeedTapViewModel vm;
  final double size;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final done = vm.isDone(number);
    final wrong = vm.flashWrong == number;
    final text = Center(
      child: Padding(
        padding: EdgeInsets.all(size * .12),
        child: FittedBox(
          child: Text(
            '$number',
            // Karo ekran genişliğine göre büyür; sistem yazı ölçeği sayıyı karodan taşırmasın.
            textScaler: TextScaler.noScaling,
            style: AppTypography.number(size * .44, height: 1),
          ),
        ),
      ),
    );
    if (done) {
      return GameSurface(
        tone: GameSurfaceTone.locked,
        semanticLabel: l.gameTapTileDone(number),
        child: Stack(
          children: [
            text,
            PositionedDirectional(
              top: size * .07,
              end: size * .07,
              child: AppIcon(AppIcons.check, size: math.max(12, size * .24), color: p.success, strokeWidth: 3),
            ),
          ],
        ),
      );
    }
    return GameSurface(
      tone: wrong ? GameSurfaceTone.wrong : GameSurfaceTone.plain,
      semanticLabel: l.gameTapTile(number),
      // Dokunuşun kendisi cevap: titreşimi ekran sonuca göre verir.
      tapHaptic: false,
      onTap: () => onTap(number),
      child: text,
    );
  }
}

/// Izgaranın üstünde büyük geri sayım: sarı daire içinde 3-2-1, altında "Hazır ol". Her sayı büyükten yerine
/// oturarak gelir; "Hareketi azalt"ta yalnız metin değişir.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.value, required this.side});

  final int value;
  final double side;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = context.reduceMotion;
    final circle = side * .42;
    final number = Text(
      '$value',
      key: ValueKey(value),
      textScaler: TextScaler.noScaling,
      style: AppTypography.display(circle * .56, color: p.onCta, height: 1),
    );
    return Semantics(
      liveRegion: true,
      label: '${l.gameTapGetReady}, $value',
      excludeSemantics: true,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: circle,
              height: circle,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.cta, shape: BoxShape.circle, boxShadow: p.cardShadow),
              child: reduce
                  ? number
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(scale: Tween(begin: 1.6, end: 1.0).animate(a), child: child),
                      ),
                      layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [?current]),
                      child: number,
                    ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: p.sf,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                boxShadow: p.cardShadow,
              ),
              child: Text(
                l.gameTapGetReady,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
