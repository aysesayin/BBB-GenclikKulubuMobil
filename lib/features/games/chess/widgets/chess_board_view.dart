import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/chess_board.dart';
import '../view_model/chess_view_model.dart';
import 'chess_piece_art.dart';
import 'chess_texts.dart';

/// Satranç tahtası: verilen kareyi doldurur. Dokunarak oynanır (önce taş, sonra kare; sürükleme yok). Seçili kare ve son
/// hamle sarı, gidilecek kareler nokta, alınacak taşlar halka, şah altındaki şah kırmızı çerçeveli. Ekran okuyucu her
/// kareyi düğme olarak okur ("e2, beyaz piyon"); klavyede oklar gezer, Enter / Boşluk seçer. [onTap] yoksa yalnız
/// gösterilir (sonuç önizlemesi).
class ChessBoardView extends StatefulWidget {
  const ChessBoardView({super.key, required this.vm, this.onTap});

  final ChessViewModel vm;
  final ValueChanged<int>? onTap;

  /// Taşın eski karesinden yenisine kayma süresi.
  static const slide = Duration(milliseconds: 200);

  @override
  State<ChessBoardView> createState() => _ChessBoardViewState();
}

class _ChessBoardViewState extends State<ChessBoardView> {
  late int _ply = widget.vm.game.moves.length;

  /// Yeni oynanan yarım hamle: taşı kayarak gelir (geri almada ve kayıttan açılışta kaymaz).
  int _sliding = -1;

  /// Klavyeyle gezilen kare; klavye kullanılmadıkça null.
  int? _cursor;
  bool _focused = false;

  @override
  void didUpdateWidget(ChessBoardView old) {
    super.didUpdateWidget(old);
    final ply = widget.vm.game.moves.length;
    _sliding = ply > _ply ? ply : (ply < _ply ? -1 : _sliding);
    _ply = ply;
  }

  /// Ekrandaki sıra (0 sol üst) ↔ kare; siyah alttayken tahta döner.
  int _squareAt(int cell) => widget.vm.flipped ? (cell ~/ 8) * 8 + 7 - cell % 8 : (7 - cell ~/ 8) * 8 + cell % 8;
  int _cellOf(int square) => _squareAt(square);

  KeyEventResult _onKey(KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    final cursor = _cursor;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      if (cursor == null || e is! KeyDownEvent) return KeyEventResult.ignored;
      widget.onTap!(cursor);
      return KeyEventResult.handled;
    }
    final (dx, dy) = switch (key) {
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.arrowUp => (0, -1),
      LogicalKeyboardKey.arrowDown => (0, 1),
      _ => (0, 0),
    };
    if (dx == 0 && dy == 0) return KeyEventResult.ignored;
    setState(() {
      if (cursor == null) {
        _cursor = widget.vm.selected ?? widget.vm.game.board.kingOf(white: widget.vm.game.whiteToMove);
        return;
      }
      final cell = _cellOf(cursor);
      _cursor = _squareAt((cell ~/ 8 + dy).clamp(0, 7) * 8 + (cell % 8 + dx).clamp(0, 7));
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final board = Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(builder: _board),
    );
    if (widget.onTap == null) {
      return Semantics(
        image: true,
        label: context.l10n.gameChessFinalBoard,
        child: ExcludeSemantics(child: board),
      );
    }
    return Focus(onKeyEvent: (_, e) => _onKey(e), onFocusChange: (v) => setState(() => _focused = v), child: board);
  }

  Widget _board(BuildContext context, BoxConstraints c) {
    final p = context.palette;
    final l = context.l10n;
    final vm = widget.vm;
    final game = vm.game;
    final onTap = widget.onTap;
    final cell = c.biggest.shortestSide / 8;
    final targets = onTap == null ? const <int>{} : vm.targets;
    final last = game.lastMove;
    final slides = _sliding == _ply && !context.reduceMotion && last != null;

    Widget piece(int square, {int? from}) {
      final art = ChessPieceArt(code: game.board[square], size: cell);
      final cellTo = _cellOf(square);
      return Positioned(
        left: cellTo % 8 * cell,
        top: cellTo ~/ 8 * cell,
        child: from == null
            ? art
            : TweenAnimationBuilder<Offset>(
                key: ValueKey(_sliding),
                tween: Tween(
                  begin: Offset(((_cellOf(from) % 8) - cellTo % 8) * cell, ((_cellOf(from) ~/ 8) - cellTo ~/ 8) * cell),
                  end: Offset.zero,
                ),
                duration: ChessBoardView.slide,
                curve: Curves.easeOutCubic,
                builder: (_, offset, child) => Transform.translate(offset: offset, child: child),
                child: art,
              ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), boxShadow: GameSurface.softShadow(p)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _SquaresPainter(
                  palette: p,
                  flipped: vm.flipped,
                  last: last == null ? null : (_cellOf(last.from), _cellOf(last.to)),
                  selected: vm.selected == null ? null : _cellOf(vm.selected!),
                  check: vm.checkedKing == null ? null : _cellOf(vm.checkedKing!),
                ),
              ),
            ),
            for (var s = 0; s < 64; s++)
              if (game.board[s] != 0 && !(slides && s == last.to)) piece(s),
            // Oynayan taş ötekilerin üstünden kayar.
            if (slides) piece(last.to, from: last.from),
            if (onTap != null) ...[
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _TargetsPainter(
                      color: p.onTile,
                      halo: p.paper,
                      cells: {for (final s in targets) _cellOf(s): _isCapture(s)},
                      cursor: _focused && _cursor != null ? _cellOf(_cursor!) : null,
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < 64; i++)
                if (_squareAt(i) case final s)
                  Positioned(
                    left: i % 8 * cell,
                    top: i ~/ 8 * cell,
                    width: cell,
                    height: cell,
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: s == vm.selected ? true : null,
                      label: [
                        ChessBoard.nameOf(s),
                        ChessTexts.piece(l, game.board[s]),
                        if (targets.contains(s)) _isCapture(s) ? l.gameChessCanTake : l.gameChessCanMove,
                        if (s == vm.checkedKing) l.gameChessCheck,
                      ].join(', '),
                      onTap: () => onTap(s),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: () {
                          if (_cursor != null) setState(() => _cursor = null);
                          onTap(s);
                        },
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  /// Seçili taş bu karede taş alıyor mu (geçerken alma dahil)?
  bool _isCapture(int square) =>
      widget.vm.game.board[square] != 0 ||
      widget.vm.game.movesFrom(widget.vm.selected!).any((m) => m.to == square && m.flag == ChessMove.enPassant);
}

/// Kareler, işaretler ve kenardaki harf / sayılar. Kare renkleri iki temada aynı.
class _SquaresPainter extends CustomPainter {
  const _SquaresPainter({required this.palette, required this.flipped, this.last, this.selected, this.check});

  final AppPalette palette;
  final bool flipped;

  /// Hücreler ekrandaki sırayla (0 sol üst).
  final (int, int)? last;
  final int? selected, check;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final cell = size.width / 8;
    final light = Color.lerp(p.tile4, p.paper, .45)!, dark = p.tile3;
    Rect at(int i) => Rect.fromLTWH(i % 8 * cell, i ~/ 8 * cell, cell, cell);
    void frame(int i, Color color, double width) => canvas.drawRect(
      at(i).deflate(width / 2),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );

    for (var i = 0; i < 64; i++) {
      canvas.drawRect(at(i), Paint()..color = (i ~/ 8 + i % 8).isEven ? light : dark);
    }
    if (last case (final from, final to)) {
      final paint = Paint()..color = p.cta.withValues(alpha: .5);
      canvas
        ..drawRect(at(from), paint)
        ..drawRect(at(to), paint);
    }
    if (check case final i?) {
      canvas.drawRect(at(i), Paint()..color = p.error.withValues(alpha: .55));
      frame(i, p.error, cell * .09);
    }
    if (selected case final i?) {
      canvas.drawRect(at(i), Paint()..color = p.cta);
      frame(i, p.onTile, cell * .06);
    }
    // Harfler alt sırada, sayılar sol sütunda; süs (ekran okuyucu kare adını zaten okur). Önizleme boyunda okunmaz, yok.
    if (cell < 32) return;
    final fontSize = (cell * .22).clamp(7.0, 13.0);
    void write(String text, Offset Function(Size) where) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: AppTypography.body(
            fontSize,
            weight: FontWeight.w900,
            color: p.onTile.withValues(alpha: .75),
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp
        ..paint(canvas, where(tp.size))
        ..dispose();
    }

    final pad = cell * .05;
    for (var i = 0; i < 8; i++) {
      write(
        'abcdefgh'[flipped ? 7 - i : i],
        (s) => Offset((i + 1) * cell - s.width - pad, size.height - s.height - pad),
      );
      write('${flipped ? i + 1 : 8 - i}', (_) => Offset(pad, i * cell + pad));
    }
  }

  @override
  bool shouldRepaint(_SquaresPainter old) =>
      old.palette != palette ||
      old.flipped != flipped ||
      old.last != last ||
      old.selected != selected ||
      old.check != check;
}

/// Gidilecek kare noktası, alınacak taş halkası ve klavye imleci; taşların üstünde.
class _TargetsPainter extends CustomPainter {
  const _TargetsPainter({required this.color, required this.halo, required this.cells, this.cursor});

  final Color color, halo;

  /// Hücre → alış mı?
  final Map<int, bool> cells;
  final int? cursor;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 8;
    for (final MapEntry(key: i, value: capture) in cells.entries) {
      final center = Offset((i % 8 + .5) * cell, (i ~/ 8 + .5) * cell);
      if (!capture) {
        canvas.drawCircle(center, cell * .15, Paint()..color = color.withValues(alpha: .7));
        continue;
      }
      for (final (c, w) in [(halo, .13), (color, .08)]) {
        canvas.drawCircle(
          center,
          cell * .42,
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * w,
        );
      }
    }
    if (cursor case final i?) {
      for (final (c, w) in [(halo, .12), (color, .06)]) {
        canvas.drawRect(
          Rect.fromLTWH(i % 8 * cell, i ~/ 8 * cell, cell, cell).deflate(cell * .06),
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * w,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_TargetsPainter old) =>
      old.color != color || old.halo != halo || old.cursor != cursor || !_sameCells(old.cells);

  bool _sameCells(Map<int, bool> other) =>
      other.length == cells.length && cells.entries.every((e) => other[e.key] == e.value);
}
