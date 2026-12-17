import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../widgets/frame/frame.dart';
import '../data/sudoku_rules.dart';

/// Karenin vurgusu: seçili karenin satır / sütun / kutusu yumuşak, aynı rakamlar turkuaz, çakışma kırmızı.
enum SudokuCellTone { plain, peer, sameDigit, selected, conflict }

/// Izgaranın tek karesi: zemin tonu, rakam (ipucu kalın mürekkep, kişinin yazdığı turkuaz, çakışan kırmızı ve altı
/// çizili) ya da 2×3 küçük not. Çizgiler ve seçim çerçevesi ızgaranın boyacısında. Rakamlar kare boyuna göre ölçeklenir;
/// yazı boyutu ayarı ızgarayı taşırmasın diye uygulanmaz (ızgara zaten ekran genişliğinde).
class SudokuCell extends StatelessWidget {
  const SudokuCell({
    super.key,
    required this.side,
    required this.value,
    required this.given,
    required this.notes,
    required this.tone,
    this.highlightNote = 0,
    this.semanticLabel,
    this.selected = false,
    this.onTap,
  });

  /// Karenin kenarı (px).
  final double side;

  /// 0 → boş.
  final int value;
  final bool given;
  final List<int> notes;
  final SudokuCellTone tone;

  /// Seçili karedeki rakam: notlarda aynı rakam turkuaz görünür (0 → yok).
  final int highlightNote;
  final String? semanticLabel;
  final bool selected;

  /// null → yalnız gösterilir (sonuç önizlemesi).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final conflict = tone == SudokuCellTone.conflict;
    final fill = switch (tone) {
      SudokuCellTone.plain => p.sf,
      SudokuCellTone.peer => p.sf2,
      SudokuCellTone.sameDigit || SudokuCellTone.selected => p.tealS,
      SudokuCellTone.conflict => p.errorSoft,
    };
    final content = value != 0
        ? _Digit(value: value, given: given, conflict: conflict, side: side)
        : notes.isEmpty
        ? const SizedBox.shrink()
        : _Notes(notes: notes, highlight: highlightNote, side: side);
    final body = AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      color: fill,
      alignment: Alignment.center,
      child: content,
    );
    final tap = onTap;
    if (tap == null) return ExcludeSemantics(child: body);
    return Pressable(
      onTap: () {
        GameFeedback.select();
        tap();
      },
      scale: PressScale.none,
      selected: selected,
      semanticLabel: semanticLabel,
      child: ExcludeSemantics(child: body),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit({required this.value, required this.given, required this.conflict, required this.side});

  final int value;
  final bool given, conflict;
  final double side;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = conflict ? p.errorText : (given ? p.ink : p.teal);
    final size = side * .56;
    final text = Text(
      '$value',
      textScaler: TextScaler.noScaling,
      style: AppTypography.number(size, weight: given ? FontWeight.w900 : FontWeight.w700, color: color, height: 1),
    );
    // Kişinin yazdığı rakam belirerek gelir (ipuçları ilk çizimde hazır); "Hareketi azalt"ta hareketsiz.
    final digit = given
        ? text
        : GamePopIn(key: ValueKey(value), from: .7, duration: const Duration(milliseconds: 200), child: text);
    if (!conflict) return digit;
    // Çakışma yalnız renkle değil: rakamın altında kalın çizgi.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        digit,
        SizedBox(height: side * .04),
        Container(
          width: side * .42,
          height: (side * .06).clamp(2.0, 4.0),
          decoration: BoxDecoration(color: p.error, borderRadius: BorderRadius.circular(2)),
        ),
      ],
    );
  }
}

/// Notlar: 1 2 3 / 4 5 6 sabit yerlerinde küçük rakamlar.
class _Notes extends StatelessWidget {
  const _Notes({required this.notes, required this.highlight, required this.side});

  final List<int> notes;
  final int highlight;
  final double side;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = side * .25;
    Widget note(int d) => Expanded(
      child: Center(
        child: notes.contains(d)
            ? Text(
                '$d',
                textScaler: TextScaler.noScaling,
                style: AppTypography.number(
                  size,
                  weight: d == highlight ? FontWeight.w900 : FontWeight.w700,
                  color: d == highlight ? p.teal : p.mut,
                  height: 1,
                ),
              )
            : null,
      ),
    );
    const cols = SudokuRules.boxCols;
    return Padding(
      padding: EdgeInsets.all(side * .08),
      child: Column(
        children: [
          for (var r = 0; r < SudokuRules.size ~/ cols; r++)
            Expanded(child: Row(children: [for (var c = 0; c < cols; c++) note(r * cols + c + 1)])),
        ],
      ),
    );
  }
}
