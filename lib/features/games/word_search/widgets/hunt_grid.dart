import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/hunt_puzzle.dart';
import 'hunt_drag.dart';
import 'hunt_painter.dart';
import 'hunt_style.dart';

/// Harf ızgarası: yüzey kartı, altta kapsüller ([HuntPainter]), üstte harfler. Genişliğe göre ölçeklenir (en çok
/// [maxWidth]); harf hücrenin yarısı boyunda, yazı ölçeğinden bağımsız (ızgara zaten iri ve taşmaz).
///
/// [onSelect] verilirse oynanır: parmak sürüklenince seçim kapsülü düz çizgide uzar, bırakınca [onSelect]; kaydırmadan
/// dokunuş ve ekran okuyucu / klavye ile hücre etkinleştirme [onTapCell]. Verilmezse (sonuç ekranı) yalnız gösterilir.
class HuntGrid extends StatefulWidget {
  const HuntGrid({
    super.key,
    required this.puzzle,
    required this.found,
    this.anchor,
    this.hint,
    this.hintSerial = 0,
    this.onSelect,
    this.onTapCell,
    this.maxWidth = 460,
  });

  final HuntPuzzle puzzle;

  /// Bulunan kelimeler (rengi [HuntPuzzle.placements] sırasından).
  final Set<String> found;
  final HuntCell? anchor;
  final HuntCell? hint;
  final int hintSerial;
  final void Function(HuntCell from, HuntCell to)? onSelect;
  final ValueChanged<HuntCell>? onTapCell;
  final double maxWidth;

  @override
  State<HuntGrid> createState() => _HuntGridState();
}

class _HuntGridState extends State<HuntGrid> with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  HuntCell? _dragFrom;
  HuntCell? _dragTo;
  String? _growing;
  double _cell = 1;

  bool get _playable => widget.onSelect != null;

  @override
  void didUpdateWidget(HuntGrid old) {
    super.didUpdateWidget(old);
    final reduce = context.reduceMotion;
    if (widget.hint != null && (old.hint != widget.hint || old.hintSerial != widget.hintSerial) && !reduce) {
      _pulse.repeat(reverse: true);
    } else if (widget.hint == null && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
    final added = widget.found.difference(old.found);
    if (added.length == 1 && !reduce) {
      _growing = added.first;
      _grow.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _grow.dispose();
    super.dispose();
  }

  void _down(Offset local) {
    final c = huntCellAt(local, _cell, widget.puzzle.size);
    GameFeedback.select();
    setState(() {
      _dragFrom = c;
      _dragTo = c;
    });
  }

  void _move(Offset local) {
    final from = _dragFrom;
    if (from == null) return;
    final to = huntSnapEnd(from, local, _cell, widget.puzzle.size);
    if (to == _dragTo) return;
    GameFeedback.select();
    setState(() => _dragTo = to);
  }

  void _up() {
    final from = _dragFrom;
    final to = _dragTo;
    setState(() => _dragFrom = _dragTo = null);
    if (from == null || to == null) return;
    if (from == to) {
      widget.onTapCell?.call(from);
    } else {
      widget.onSelect?.call(from, to);
    }
  }

  void _cancel() {
    if (mounted) setState(() => _dragFrom = _dragTo = null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final size = widget.puzzle.size;
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.min(c.maxWidth, widget.maxWidth);
        final pad = (width * .025).clamp(4.0, 12.0);
        final cell = (width - 2 * pad) / size;
        _cell = cell;
        final letters = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < size; r++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [for (var k = 0; k < size; k++) _cellOf(context, HuntCell(r, k), cell)],
              ),
          ],
        );
        final grid = SizedBox.square(
          dimension: cell * size,
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_pulse, _grow]),
                  builder: (context, _) => CustomPaint(painter: _painter(p, cell)),
                ),
              ),
              if (_playable)
                RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: {
                    HuntDragRecognizer: GestureRecognizerFactoryWithHandlers<HuntDragRecognizer>(
                      () => HuntDragRecognizer(debugOwner: this),
                      (g) => g
                        ..onDown = _down
                        ..onMove = _move
                        ..onUp = _up
                        ..onCancel = _cancel,
                    ),
                  },
                  child: letters,
                )
              else
                ExcludeSemantics(child: letters),
            ],
          ),
        );
        return Center(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: l.gameHuntGrid(size),
            child: Container(
              padding: EdgeInsets.all(pad),
              decoration: BoxDecoration(
                color: p.sf,
                borderRadius: BorderRadius.circular(AppRadii.tile),
                boxShadow: GameSurface.softShadow(p),
              ),
              // Çerçeve önde: kalınlığı iç alanı daraltmasın (hücreler genişliği tam paylaşır).
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.tile),
                border: Border.all(color: p.line),
              ),
              child: grid,
            ),
          ),
        );
      },
    );
  }

  HuntPainter _painter(AppPalette p, double cell) {
    final colors = huntColors(p);
    final strokes = <HuntStroke>[
      for (final (i, x) in widget.puzzle.placements.indexed)
        if (widget.found.contains(x.word))
          huntFoundStroke(
            x,
            colors[i % colors.length],
            grow: x.word == _growing ? Curves.easeOutCubic.transform(_grow.value) : 1,
          ),
    ];
    final sel = huntSelectColor(p);
    final from = _dragFrom ?? widget.anchor;
    final to = _dragTo ?? widget.anchor;
    if (from != null && to != null) {
      strokes.add(HuntStroke(from: from, to: to, fill: sel.fill, edge: sel.edge, edgeWidth: 2));
    }
    return HuntPainter(
      cell: cell,
      strokes: strokes,
      hint: widget.hint,
      hintColor: huntHintColor(p),
      hintPulse: _pulse.value,
    );
  }

  Widget _cellOf(BuildContext context, HuntCell c, double cell) {
    final p = context.palette;
    final l = context.l10n;
    final letter = widget.puzzle.letterAt(c);
    final inFound = widget.puzzle.placements.any((x) => widget.found.contains(x.word) && x.cells.contains(c));
    final base = l.gameHuntCell(c.row + 1, c.col + 1, letter);
    final label = c == widget.hint ? l.gameHuntCellHint(base) : (inFound ? l.gameHuntCellFound(base) : base);
    final text = Center(
      child: Text(
        letter,
        textScaler: TextScaler.noScaling,
        style: AppTypography.display(
          cell * .5,
          weight: inFound ? FontWeight.w900 : FontWeight.w800,
          color: p.ink,
          height: 1,
        ),
      ),
    );
    if (!_playable) return SizedBox.square(dimension: cell, child: text);
    return SizedBox.square(
      dimension: cell,
      child: Pressable(
        onTap: () => widget.onTapCell?.call(c),
        scale: PressScale.none,
        overlay: false,
        circle: true,
        // Yalnız başlangıç hücresi "seçili" okunur; ötekiler için seçim bilgisi söylenmez.
        selected: c == widget.anchor ? true : null,
        semanticLabel: label,
        child: ExcludeSemantics(child: text),
      ),
    );
  }
}
