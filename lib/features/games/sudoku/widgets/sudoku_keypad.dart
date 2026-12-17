import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/sudoku_rules.dart';
import '../view_model/sudoku_view_model.dart';

/// Mini Sudoku'ya özgü çizgi ikonlar (24×24).
abstract final class SudokuIcons {
  /// Kalem (Not modu).
  static const pencil = 'M4 20h4L18.5 9.5a2.1 2.1 0 0 0-3-3L5 17v3zM13.5 8.5l3 3';

  /// Geri silme (Sil).
  static const erase = 'M21 5H9l-6 7 6 7h12a1 1 0 0 0 1-1V6a1 1 0 0 0-1-1zM17 9.5l-5 5M12 9.5l5 5';
}

/// Rakam tuşları (tek satırda 6 ya da [columns] = 3 ile 2×3) ve altında Sil / Not. Not modunda rakam tuşları turkuaz
/// çerçeveli ve kalem işaretli; altı kez çakışmasız yerleşen rakamın tuşu sönük ve onay işaretli. Seçili kare ipucuysa
/// tuşlar pasif.
class SudokuKeypad extends StatelessWidget {
  const SudokuKeypad({
    super.key,
    required this.vm,
    required this.onDigit,
    required this.onErase,
    required this.onToggleNotes,
    this.columns = SudokuRules.size,
  });

  final SudokuViewModel vm;
  final ValueChanged<int> onDigit;
  final VoidCallback onErase, onToggleNotes;
  final int columns;

  static const gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final keyHeight = easy ? 60.0 : 56.0;
    final actionHeight = easy ? 56.0 : 48.0;
    final l = context.l10n;
    final sel = vm.selected;
    final editable = sel != null && !vm.isGiven(sel);
    final canErase = editable && (vm.valueAt(sel) != 0 || vm.notesAt(sel).isNotEmpty);
    Widget row(List<Widget> keys, double height) => SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < keys.length; i++) ...[if (i > 0) const SizedBox(width: gap), Expanded(child: keys[i])],
        ],
      ),
    );
    final digits = [
      for (var d = 1; d <= SudokuRules.size; d++)
        _DigitKey(digit: d, notes: vm.notesMode, done: vm.digitDone(d), onTap: editable ? () => onDigit(d) : null),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var start = 0; start < digits.length; start += columns) ...[
          if (start > 0) const SizedBox(height: gap),
          row(digits.sublist(start, start + columns), keyHeight),
        ],
        const SizedBox(height: gap + 2),
        row([
          _ActionKey(icon: SudokuIcons.erase, label: l.gameSudokuErase, onTap: canErase ? onErase : null),
          _ActionKey(
            icon: SudokuIcons.pencil,
            label: l.gameSudokuNotes,
            semanticLabel: l.gameSudokuNotesMode,
            toggled: vm.notesMode,
            onTap: onToggleNotes,
          ),
        ], actionHeight),
      ],
    );
  }
}

/// Tuş yüzeyi: çerçevenin karo görünümü ([GameSurface] renkleri), basınca küçülür; pasifken düz ve sönük.
class _KeyFace extends StatelessWidget {
  const _KeyFace({required this.child, required this.onTap, required this.semanticLabel, this.tone, this.toggled});

  final Widget child;
  final VoidCallback? onTap;
  final String semanticLabel;
  final GameSurfaceTone? tone;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = GameSurface.colorsOf(p, onTap == null ? GameSurfaceTone.muted : (tone ?? GameSurfaceTone.plain));
    final br = BorderRadius.circular(12);
    return Pressable(
      onTap: onTap == null
          ? null
          : () {
              GameFeedback.tap();
              onTap!();
            },
      scale: PressScale.small,
      borderRadius: br,
      semanticLabel: semanticLabel,
      toggled: toggled,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : GameSurface.toneDuration,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: c.fill,
            borderRadius: br,
            border: Border.all(color: c.border, width: c.borderWidth),
            boxShadow: c.raised ? GameSurface.softShadow(p) : const [],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          alignment: Alignment.center,
          child: IconTheme.merge(
            data: IconThemeData(color: c.foreground),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: c.foreground),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _DigitKey extends StatelessWidget {
  const _DigitKey({required this.digit, required this.notes, required this.done, required this.onTap});

  final int digit;
  final bool notes, done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final enabled = onTap != null;
    final color = !enabled || (done && !notes) ? p.mut : (notes ? p.teal : p.ink);
    final mark = notes ? SudokuIcons.pencil : (done ? AppIcons.check : null);
    return _KeyFace(
      onTap: onTap,
      tone: notes ? GameSurfaceTone.selected : (done ? GameSurfaceTone.locked : GameSurfaceTone.plain),
      semanticLabel: notes ? l.gameSudokuKeyNote(digit) : (done ? l.gameSudokuKeyDone(digit) : '$digit'),
      // İşaret (kalem / onay) tuşun sağ üst köşesinde, rakamın üstüne binmez.
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$digit', style: AppTypography.number(notes ? 22 : 26, color: color, height: 1)),
            ),
          ),
          if (mark != null && enabled)
            Positioned(
              top: 2,
              right: 0,
              child: AppIcon(mark, size: 12, color: notes ? p.teal : p.successText, strokeWidth: 2.6),
            ),
        ],
      ),
    );
  }
}

/// Sil / Not: ikon + ad; Not tuşunda yanında Açık / Kapalı rozeti (durum yalnız renkle belli olmasın).
class _ActionKey extends StatelessWidget {
  const _ActionKey({required this.icon, required this.label, required this.onTap, this.semanticLabel, this.toggled});

  final String icon, label;
  final String? semanticLabel;
  final VoidCallback? onTap;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final on = toggled;
    final ink = onTap == null ? p.mut : (on ?? false ? p.teal : p.ink);
    return _KeyFace(
      onTap: onTap,
      tone: on ?? false ? GameSurfaceTone.selected : GameSurfaceTone.plain,
      semanticLabel: semanticLabel ?? label,
      toggled: on,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 20, color: ink),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTypography.body(15, weight: FontWeight.w900, color: ink),
            ),
            if (on != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: on ? p.teal : p.sf2,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  on ? l.gameSudokuOn : l.gameSudokuOff,
                  style: AppTypography.body(12, weight: FontWeight.w900, color: on ? p.sf : p.mut),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
