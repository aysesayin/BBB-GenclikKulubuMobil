import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/puzzle_view_model.dart';
import 'puzzle_drag.dart';
import 'puzzle_motion.dart';
import 'puzzle_picture.dart';
import 'puzzle_tile.dart';

/// n×n tahta: tepside ince aralıklı, yuvarlak köşeli parçalar ([GameSurface]). Her parça resmin tamamını kendi
/// dilimiyle kırpar. Yer değiştiren iki parça kayarak birbirinin yerine geçer; sürüklenen parça parmağı izler,
/// bırakılacağı yer çöker ve seçili tonuna geçer. Çözülünce aralıklar ve köşeler kapanır, resim tek parça görünür;
/// gösteri bitince [onRevealed]. "Hareketi azalt"ta her şey hemen son hâlinde.
class PuzzleBoard extends StatefulWidget {
  const PuzzleBoard({super.key, required this.vm, required this.side, required this.peek, required this.onRevealed});

  final PuzzleViewModel vm;
  final double side;
  final bool peek;
  final VoidCallback onRevealed;

  /// "Göz at" basılıyken tahtanın üstünde beliren tam resim (testler saydamlığına bakar).
  static const peekKey = ValueKey('puzzle-peek');

  @override
  State<PuzzleBoard> createState() => _BoardState();
}

class _BoardState extends State<PuzzleBoard> with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(vsync: this, duration: PuzzleMotion.reveal)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onRevealed();
    });
  late final CurvedAnimation _closed = CurvedAnimation(parent: _reveal, curve: PuzzleMotion.revealClose);

  /// Son görülen dizilim: değişince kımıldayan parçalar öne alınır (kayarken komşunun altında kalmasın).
  late List<int> _last = widget.vm.order;
  Set<int> _raised = const {};

  /// Sürükleme: başladığı konum, parmağın yolu, bırakılacak konum.
  int? _from;
  Offset _delta = Offset.zero;
  int? _over;

  PuzzleViewModel get _vm => widget.vm;
  int get _n => _vm.size;

  @override
  void initState() {
    super.initState();
    // Çözülmüş tahta yeniden kurulduysa aralıklar zaten kapalı.
    if (_vm.solved) _reveal.forward(from: PuzzleMotion.revealClose.end);
  }

  @override
  void didUpdateWidget(PuzzleBoard old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _closed.dispose();
    _reveal.dispose();
    super.dispose();
  }

  /// Dizilim değiştiyse (yer değiştirme): kımıldayanları öne al, titreşimi ver (yerine oturan → doğru, yoksa seçim;
  /// çözümün kazanma titreşimi sayfada); çözüldüyse gösteriyi başlat.
  void _sync() {
    final now = _vm.order;
    final before = _last;
    if (!listEquals(now, before)) {
      _raised = {
        for (var i = 0; i < now.length && i < before.length; i++)
          if (now[i] != before[i]) now[i],
      };
      _last = now;
      if (now.length == before.length) {
        final settled = [
          for (var i = 0; i < now.length; i++)
            if (now[i] == i && before[i] != i) i,
        ].isNotEmpty;
        // Çözümün kazanma titreşimi sayfada (_BodyState._onVm).
        if (!_vm.solved) {
          if (settled) {
            GameFeedback.correct();
          } else {
            GameFeedback.select();
          }
        }
      }
    }
    if (_vm.solved && _reveal.isDismissed) _reveal.forward();
  }

  /// [local] noktasının üstündeki konum; tahta dışı → null.
  int? _slotAt(Offset local) {
    final side = widget.side;
    if (local.dx < 0 || local.dy < 0 || local.dx >= side || local.dy >= side) return null;
    final cell = side / _n;
    return (local.dy ~/ cell).clamp(0, _n - 1) * _n + (local.dx ~/ cell).clamp(0, _n - 1);
  }

  bool _movable(int? at) => at != null && !_vm.finished && !_vm.isPlaced(at);

  void _tapUp(TapUpDetails d) {
    final at = _slotAt(d.localPosition);
    if (!_movable(at)) return;
    // Seçme / bırakma burada titrer; yer değiştirmenin titreşimi [_sync]'te (yerine oturduysa "doğru").
    final s = _vm.selected;
    if (s == null || s == at) GameFeedback.select();
    _vm.tap(at!);
  }

  void _panStart(DragStartDetails d) {
    final at = _slotAt(d.localPosition);
    if (!_movable(at)) return;
    GameFeedback.select();
    setState(() {
      _from = at;
      _delta = Offset.zero;
      _over = null;
      _raised = {_vm.pieceAt(at!)};
    });
  }

  void _panUpdate(DragUpdateDetails d) {
    final from = _from;
    if (from == null) return;
    final cell = widget.side / _n;
    _delta += d.delta;
    // Hedef, parçanın ortasının altındaki konum.
    final at = _slotAt(Offset((from % _n + .5) * cell, (from ~/ _n + .5) * cell) + _delta);
    setState(() => _over = at == from || !_movable(at) ? null : at);
  }

  void _panEnd() {
    final from = _from;
    if (from == null) return;
    final to = _over;
    if (to != null && !_vm.finished) unawaited(_vm.swap(from, to));
    setState(() {
      _from = null;
      _over = null;
      _delta = Offset.zero;
      _sync();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final vm = _vm;
    final n = _n;
    // Öndekiler en sonda: kımıldayan, seçili, en üstte sürüklenen.
    final from = _from;
    final back = <int>[], front = <int>[];
    for (var pos = 0; pos < vm.pieceCount; pos++) {
      if (pos == from) continue;
      (pos == vm.selected || _raised.contains(vm.pieceAt(pos)) ? front : back).add(pos);
    }
    final layers = [...back, ...front, ?from];
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (r) => r.onTapUp = _tapUp,
        ),
        PuzzlePieceDrag: GestureRecognizerFactoryWithHandlers<PuzzlePieceDrag>(
          () => PuzzlePieceDrag(canStart: (at) => _movable(_slotAt(at))),
          (r) => r
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = _panStart
            ..onUpdate = _panUpdate
            ..onEnd = ((_) => _panEnd())
            ..onCancel = _panEnd,
        ),
      },
      child: AnimatedBuilder(
        animation: _reveal,
        builder: (context, _) {
          final closed = _closed.value;
          final whole = PuzzleMotion.revealWhole.transform(_reveal.value);
          final gap = PuzzleMotion.gap * (1 - closed);
          final tile = (widget.side - (n + 1) * gap) / n;
          final step = tile + gap;
          final picture = PuzzlePicture(photo: vm.photo, scene: vm.scene, side: n * tile, cacheSide: widget.side);
          return ClipRRect(
            borderRadius: BorderRadius.circular(PuzzleMotion.boardRadius),
            child: ColoredBox(
              color: p.sf2,
              child: Stack(
                children: [
                  for (final pos in layers)
                    _pieceAt(
                      pos,
                      l: l,
                      reduce: reduce,
                      gap: gap,
                      tile: tile,
                      step: step,
                      closed: closed,
                      picture: picture,
                    ),
                  if (whole > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: whole,
                          child: PuzzlePicture(photo: vm.photo, scene: vm.scene, side: widget.side),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        key: PuzzleBoard.peekKey,
                        opacity: widget.peek ? .92 : 0,
                        duration: reduce ? Duration.zero : PuzzleMotion.peek,
                        child: PuzzlePicture(photo: vm.photo, scene: vm.scene, side: widget.side),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// [pos] konumundaki parça. Konum "parça birimiyle" canlandırılır (aralık kapanırken de doğru yerde kalsın).
  Widget _pieceAt(
    int pos, {
    required AppLocalizations l,
    required bool reduce,
    required double gap,
    required double tile,
    required double step,
    required double closed,
    required Widget picture,
  }) {
    final vm = _vm;
    final n = _n;
    final piece = vm.pieceAt(pos);
    final placed = vm.isPlaced(pos);
    final selected = vm.selected == pos;
    final dragging = pos == _from;
    final target = Offset((pos % n).toDouble(), (pos ~/ n).toDouble()) + (dragging ? _delta / step : Offset.zero);
    final label = placed
        ? l.gamePuzzlePieceDone(pos + 1)
        : selected
        ? l.gamePuzzlePieceSelected(pos + 1)
        : l.gamePuzzlePiece(pos + 1);
    return TweenAnimationBuilder<Offset>(
      key: ValueKey(piece),
      tween: Tween(end: target),
      duration: dragging || reduce ? Duration.zero : PuzzleMotion.slide,
      curve: Curves.easeOutCubic,
      builder: (context, u, child) =>
          Positioned(left: gap + u.dx * step, top: gap + u.dy * step, width: tile, height: tile, child: child!),
      child: Semantics(
        container: true,
        button: !placed,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: placed || vm.finished ? null : () => vm.tap(pos),
        child: PuzzleTile(
          piece: piece,
          n: n,
          tile: tile,
          radius: PuzzleMotion.pieceRadius * (1 - closed),
          closed: closed,
          picture: picture,
          placed: placed,
          lifted: dragging || selected,
          sunk: pos == _over,
        ),
      ),
    );
  }
}
