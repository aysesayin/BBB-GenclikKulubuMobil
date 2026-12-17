import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/sudoku_rules.dart';
import '../view_model/sudoku_view_model.dart';
import 'sudoku_cell.dart';

/// 6×6 ızgara: verilen alana sığan en büyük kare. Kare sınırları ince (`line`), kutu sınırları ve dış çerçeve kalın
/// (`borderStrong`); seçili kare turkuaz çerçeveli. [onTap] yoksa yalnız gösterilir (sonuç önizlemesi: tek görsel,
/// ekran okuyucuda "Çözülmüş ızgara").
class SudokuBoard extends StatelessWidget {
  const SudokuBoard({super.key, required this.vm, this.onTap, this.alignment = Alignment.center});

  final SudokuViewModel vm;
  final ValueChanged<int>? onTap;

  /// Kare, verilen alandan dar kalırsa nereye yerleşir.
  final AlignmentGeometry alignment;

  static const radius = 14.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final side = math.min(c.maxWidth, c.maxHeight.isFinite ? c.maxHeight : c.maxWidth).floorToDouble();
      return Align(
        alignment: alignment,
        child: SizedBox.square(dimension: side, child: _board(context, side)),
      );
    },
  );

  Widget _board(BuildContext context, double side) {
    final p = context.palette;
    final l = context.l10n;
    const n = SudokuRules.size;
    final cell = side / n;
    final interactive = onTap != null;
    final sel = vm.selected;
    final selValue = sel == null ? 0 : vm.valueAt(sel);

    Widget cellAt(int i) {
      final value = vm.valueAt(i);
      final given = vm.isGiven(i);
      final conflict = vm.isConflict(i);
      final tone = conflict
          ? SudokuCellTone.conflict
          : i == sel
          ? SudokuCellTone.selected
          : vm.sameDigitAsSelected(i)
          ? SudokuCellTone.sameDigit
          : vm.isPeerOfSelected(i)
          ? SudokuCellTone.peer
          : SudokuCellTone.plain;
      final notes = value == 0 ? vm.notesAt(i) : const <int>[];
      return SudokuCell(
        side: cell,
        value: value,
        given: given,
        notes: notes,
        tone: tone,
        highlightNote: selValue,
        selected: i == sel,
        semanticLabel: interactive ? _label(l, i, value, given, conflict, notes) : null,
        onTap: interactive ? () => onTap!(i) : null,
      );
    }

    final grid = Column(
      children: [
        for (var r = 0; r < n; r++)
          Expanded(
            child: Row(children: [for (var c = 0; c < n; c++) Expanded(child: cellAt(SudokuRules.indexOf(r, c)))]),
          ),
      ],
    );
    final board = DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), boxShadow: GameSurface.softShadow(p)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            grid,
            IgnorePointer(
              child: CustomPaint(
                painter: _GridPainter(
                  thin: p.line,
                  thick: p.borderStrong,
                  selection: interactive ? p.teal : null,
                  selected: interactive ? sel : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (interactive) return board;
    return Semantics(
      image: true,
      label: l.gameSudokuSolvedGrid,
      child: ExcludeSemantics(child: board),
    );
  }

  /// Karenin ekran okuyucu metni (ızgaradaki etiketin aynısı).
  static String cellLabel(AppLocalizations l, SudokuViewModel vm, int i) {
    final value = vm.valueAt(i);
    return _label(l, i, value, vm.isGiven(i), vm.isConflict(i), value == 0 ? vm.notesAt(i) : const []);
  }

  /// "Satır 2, sütun 5, boş / 4 / ipucu 4 / 4, çakışma / notlar 1, 3".
  static String _label(AppLocalizations l, int i, int value, bool given, bool conflict, List<int> notes) {
    final state = value == 0
        ? (notes.isEmpty ? l.gameSudokuEmpty : l.gameSudokuNotesOf(notes.join(', ')))
        : given
        ? (conflict ? l.gameSudokuConflict(l.gameSudokuGiven(value)) : l.gameSudokuGiven(value))
        : (conflict ? l.gameSudokuConflict('$value') : '$value');
    return l.gameSudokuCell(SudokuRules.rowOf(i) + 1, SudokuRules.colOf(i) + 1, state);
  }
}

/// İnce kare çizgileri, kalın kutu çizgileri, dış çerçeve ve seçili karenin turkuaz çerçevesi.
class _GridPainter extends CustomPainter {
  _GridPainter({required this.thin, required this.thick, this.selection, this.selected});

  final Color thin, thick;
  final Color? selection;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    const n = SudokuRules.size;
    final cell = size.width / n;
    final thinPaint = Paint()
      ..color = thin
      ..strokeWidth = 1;
    final thickPaint = Paint()
      ..color = thick
      ..strokeWidth = 2;
    for (var k = 1; k < n; k++) {
      final d = k * cell;
      if (k % SudokuRules.boxRows != 0) canvas.drawLine(Offset(0, d), Offset(size.width, d), thinPaint);
      if (k % SudokuRules.boxCols != 0) canvas.drawLine(Offset(d, 0), Offset(d, size.height), thinPaint);
    }
    // Kalın çizgiler ince çizgilerin kesiştiği yerde üstte kalsın.
    for (var k = 1; k < n; k++) {
      final d = k * cell;
      if (k % SudokuRules.boxRows == 0) canvas.drawLine(Offset(0, d), Offset(size.width, d), thickPaint);
      if (k % SudokuRules.boxCols == 0) canvas.drawLine(Offset(d, 0), Offset(d, size.height), thickPaint);
    }
    const border = 2.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(border / 2),
        const Radius.circular(SudokuBoard.radius - border / 2),
      ),
      Paint()
        ..color = thick
        ..style = PaintingStyle.stroke
        ..strokeWidth = border,
    );
    final s = selected;
    final color = selection;
    if (s != null && color != null) {
      final rect = Rect.fromLTWH(SudokuRules.colOf(s) * cell, SudokuRules.rowOf(s) * cell, cell, cell).deflate(2.25);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.thin != thin || old.thick != thick || old.selection != selection || old.selected != selected;
}
