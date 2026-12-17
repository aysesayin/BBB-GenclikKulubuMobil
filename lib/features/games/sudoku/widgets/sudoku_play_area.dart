import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/a11y.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/sudoku_rules.dart';
import '../view_model/sudoku_view_model.dart';
import 'sudoku_board.dart';
import 'sudoku_keypad.dart';
import 'sudoku_status.dart';

/// Oyun gövdesi: durum satırı, sığan en büyük kare ızgara ve tuş takımı. Dikey ekranda alt alta (ızgara ekran
/// genişliğinde); yatay ekranda ızgara solda (ekran yüksekliğinde), durum ve tuşlar (2×3) sağda. Dikeyde sığmazsa (çok
/// kısa ekran, çok büyük yazı) ızgara [minBoard] boyda kalır ve gövde kayar, yatayda yalnız sağ sütun kayar; taşma
/// olmaz. Donanım klavyesi: 1–6 yazar, Sil / Delete siler, oklar seçimi taşır, N Not modunu açar.
class SudokuPlayArea extends StatelessWidget {
  const SudokuPlayArea({super.key, required this.vm, this.reward = 0, this.inTour = false});

  final SudokuViewModel vm;
  final int reward;

  /// Oyun bugünün Günün Turu'nda: durum satırının altında hata şartı ([SudokuStatus]).
  final bool inTour;

  /// Izgaranın en küçük kenarı (bundan küçük kalacaksa gövde kayar).
  static const minBoard = 216.0;

  /// Yatay düzende sağ sütunun en küçük genişliği.
  static const _sideColumn = 210.0;

  void _digit(BuildContext context, int d) {
    final mistakes = vm.mistakes;
    final pending = vm.input(d);
    // Rakam çakıştıysa (hatalı giriş sayıldı) uyarı titreşimi (Not modunda sayılmaz); kazanma titreşimi ekranın işi.
    if (vm.mistakes > mistakes) GameFeedback.wrong();
    _announce(context);
    unawaited(pending);
  }

  void _erase(BuildContext context) {
    final pending = vm.erase();
    _announce(context);
    unawaited(pending);
  }

  /// Ekran okuyucu açıkken odak tuştayken de karenin yeni hâli söylenir ("Satır 1, sütun 2, 4, çakışma").
  void _announce(BuildContext context) {
    final sel = vm.selected;
    if (sel == null || !(MediaQuery.maybeAccessibleNavigationOf(context) ?? false)) return;
    context.announce(SudokuBoard.cellLabel(context.l10n, vm, sel));
  }

  KeyEventResult _onKey(BuildContext context, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    final digit = int.tryParse(e.character ?? '');
    if (digit != null && digit >= 1 && digit <= SudokuRules.size) {
      _digit(context, digit);
      return KeyEventResult.handled;
    }
    final move = switch (key) {
      LogicalKeyboardKey.arrowUp => (-1, 0),
      LogicalKeyboardKey.arrowDown => (1, 0),
      LogicalKeyboardKey.arrowLeft => (0, -1),
      LogicalKeyboardKey.arrowRight => (0, 1),
      _ => null,
    };
    if (move case (final dr, final dc)) {
      vm.moveSelection(dr, dc);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      _erase(context);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN) {
      vm.toggleNotesMode();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, e) => _onKey(context, e),
    child: LayoutBuilder(builder: (context, box) => _layout(context, box)),
  );

  Widget _layout(BuildContext context, BoxConstraints box) {
    // Boş yer ızgaranın daha çok altında kalır: ızgara durum satırına yakın, tuşlar başparmağın altında.
    final board = SudokuBoard(vm: vm, onTap: vm.select, alignment: const Alignment(0, -.5));
    final status = SudokuStatus(vm: vm, reward: reward, inTour: inTour);
    Widget keypad(int columns) => SudokuKeypad(
      vm: vm,
      columns: columns,
      onDigit: (d) => _digit(context, d),
      onErase: () => _erase(context),
      onToggleNotes: vm.toggleNotesMode,
    );
    final wide = box.maxWidth > box.maxHeight * 1.15 && box.maxWidth - box.maxHeight >= _sideColumn;
    if (wide) {
      // Izgara yerinde durur; sağ sütun sığmazsa (çok büyük yazı) yalnız o kayar.
      final side = math.min(box.maxHeight, box.maxWidth - 16 - _sideColumn);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(dimension: side, child: board),
          const SizedBox(width: 16),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [status, const SizedBox(height: 14), keypad(SudokuRules.boxCols)],
              ),
            ),
          ),
        ],
      );
    }
    // Sığarsa gövde tam dolar (kaydırılacak yer yok); sığmazsa ızgara [minBoard] boyda kalır, gövde kayar.
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: IntrinsicHeight(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              status,
              const SizedBox(height: 14),
              Expanded(
                child: _MinIntrinsicHeight(height: math.min(box.maxWidth, minBoard), child: board),
              ),
              const SizedBox(height: 16),
              keypad(SudokuRules.size),
            ],
          ),
        ),
      ),
    );
  }
}

/// İçsel yüksekliği [height] olan sarmalayıcı: ızgaranın LayoutBuilder'ı içsel ölçü veremez; [IntrinsicHeight] içinde
/// ızgara en az bu boyda sayılır.
class _MinIntrinsicHeight extends SingleChildRenderObjectWidget {
  const _MinIntrinsicHeight({required this.height, super.child});

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMinIntrinsicHeight(height);

  @override
  void updateRenderObject(BuildContext context, _RenderMinIntrinsicHeight renderObject) => renderObject.height = height;
}

class _RenderMinIntrinsicHeight extends RenderProxyBox {
  _RenderMinIntrinsicHeight(this._height);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height;

  @override
  double computeMaxIntrinsicHeight(double width) => _height;

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;
}
