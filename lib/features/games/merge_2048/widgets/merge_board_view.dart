import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/merge_board.dart';

/// 2048 tahtası: verilen kareyi doldurur. Karolar eski yerinden yenisine kayar, birleşen ve yeni gelen karo belirir
/// ("Hareketi azalt"ta anında). [onMove] verilirse parmak kaydırması hamle yapar; aynı hamleler ok düğmelerinde de var.
///
/// Yön ve sütunlar dile göre çevrilmez: Arapçada da sol soldur.
class MergeBoardView extends StatefulWidget {
  const MergeBoardView({super.key, required this.board, required this.semanticLabel, this.onMove});

  final MergeBoard board;
  final String semanticLabel;
  final ValueChanged<MergeDirection>? onMove;

  /// Karoların kayma süresi.
  static const slide = Duration(milliseconds: 110);

  /// Satırların okunuşu: "1. satır: 2, boş, 4, boş. 2. satır: …".
  static String rowsOf(AppLocalizations l, MergeBoard board) {
    final cells = board.cells;
    return [
      for (var r = 0; r < MergeBoard.size; r++)
        l.gameMergeRow(
          r + 1,
          [
            for (var c = 0; c < MergeBoard.size; c++)
              if (cells[r * MergeBoard.size + c] case final v) v == 0 ? l.gameMergeEmpty : '$v',
          ].join(', '),
        ),
    ].join('. ');
  }

  @override
  State<MergeBoardView> createState() => _MergeBoardViewState();
}

class _MergeBoardViewState extends State<MergeBoardView> {
  /// Hamle için gereken kayma: bırakmayı beklemeden bu kadar kayınca oynanır, her dokunuşta bir hamle.
  static const _threshold = 22.0;

  Offset? _start;

  void _onMove(PointerMoveEvent e) {
    final start = _start;
    if (start == null) return;
    final d = e.position - start;
    if (d.distance < _threshold) return;
    _start = null;
    widget.onMove!(
      d.dx.abs() > d.dy.abs()
          ? (d.dx > 0 ? MergeDirection.right : MergeDirection.left)
          : (d.dy > 0 ? MergeDirection.down : MergeDirection.up),
    );
  }

  @override
  Widget build(BuildContext context) {
    final board = Semantics(
      container: true,
      image: widget.onMove == null ? true : null,
      label: widget.semanticLabel,
      child: ExcludeSemantics(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(builder: _board),
        ),
      ),
    );
    if (widget.onMove == null) return board;
    // Tahtadaki kaydırma hep oyunundur: gövde kaydırılabilir olsa da (küçük ekran) sayfa oynamaz.
    return RawGestureDetector(
      gestures: {
        EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _start = e.position,
        onPointerMove: _onMove,
        onPointerUp: (_) => _start = null,
        onPointerCancel: (_) => _start = null,
        child: board,
      ),
    );
  }

  Widget _board(BuildContext context, BoxConstraints c) {
    final p = context.palette;
    final side = c.biggest.shortestSide;
    final gap = side * .028;
    final cell = (side - gap * (MergeBoard.size + 1)) / MergeBoard.size;
    final radius = BorderRadius.circular(cell * .16);
    final duration = context.reduceMotion ? Duration.zero : MergeBoardView.slide;
    double at(int i) => gap + i * (cell + gap);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.lerp(p.sf2, p.mut, .28),
        borderRadius: BorderRadius.circular(cell * .16 + gap),
        boxShadow: GameSurface.softShadow(p),
      ),
      child: Stack(
        children: [
          for (var i = 0; i < MergeBoard.cellCount; i++)
            Positioned(
              left: at(i % MergeBoard.size),
              top: at(i ~/ MergeBoard.size),
              width: cell,
              height: cell,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color.lerp(p.sf2, p.mut, .1), borderRadius: radius),
              ),
            ),
          for (final t in widget.board.tiles)
            AnimatedPositioned(
              key: ValueKey(t.id),
              duration: duration,
              curve: Curves.easeOutCubic,
              left: at(t.col),
              top: at(t.row),
              width: cell,
              height: cell,
              child: switch (t.from) {
                MergeTileOrigin.slid || MergeTileOrigin.absorbed => MergeTileFace(value: t.value, side: cell),
                // Kayan karolar yerine varınca belirir.
                MergeTileOrigin.merged => GamePopIn(
                  delay: MergeBoardView.slide * .7,
                  duration: const Duration(milliseconds: 200),
                  child: MergeTileFace(value: t.value, side: cell),
                ),
                MergeTileOrigin.spawned => GamePopIn(
                  delay: MergeBoardView.slide,
                  duration: const Duration(milliseconds: 180),
                  from: .4,
                  child: MergeTileFace(value: t.value, side: cell),
                ),
              },
            ),
        ],
      ),
    );
  }
}

/// Tek karo: değerine göre renk, ortada sayı. Sayı karoya sığacak boydadır, yazı ölçeğiyle büyümez (zaten iridir).
class MergeTileFace extends StatelessWidget {
  const MergeTileFace({super.key, required this.value, required this.side});

  final int value;
  final double side;

  /// (dolgu, yazı): açıktan koyuya; 2048 BU'AN moru. İki temada aynı.
  static (Color, Color) colorsOf(AppPalette p, int value) => switch (value) {
    2 => (p.paper, p.onTile),
    4 => (p.tile4, p.onTile),
    8 => (p.tile5, p.onTile),
    16 => (p.tile6, p.onTile),
    32 => (p.tile2, p.onTile),
    64 => (p.tile3, p.onTile),
    128 => (p.grn, p.onTile),
    256 => (p.cta, p.onCta),
    512 => (p.tile1, p.onTile),
    1024 => (p.buanGlow, p.onTile),
    2048 => (p.buanFill, p.onBuan),
    4096 => (p.glow, p.onTile),
    _ => (p.night, p.onNight),
  };

  @override
  Widget build(BuildContext context) {
    final (fill, ink) = colorsOf(context.palette, value);
    final digits = '$value'.length;
    return Container(
      alignment: Alignment.center,
      padding: EdgeInsets.all(side * .06),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(side * .16),
        border: Border.all(color: context.palette.onTile.withValues(alpha: .16), width: 1.5),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$value',
          textScaler: TextScaler.noScaling,
          style: AppTypography.number(
            side *
                (digits < 3
                    ? .46
                    : digits == 3
                    ? .38
                    : .31),
            color: ink,
            height: 1,
          ),
        ),
      ),
    );
  }
}
