import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/word_rules.dart';
import 'word_tile.dart';

/// Türkçe Q ekran klavyesi. Her satır 11 birim genişliğinde: üst satır 10 harf + iki yarım boşluk,
/// alt satırda Gir ve Sil 1,5'er birim.
class WordKeyboard extends StatelessWidget {
  const WordKeyboard({super.key, required this.states, required this.onLetter, required this.onEnter, required this.onDelete});

  static const rows = [
    ['E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P', 'Ğ', 'Ü'],
    ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L', 'Ş', 'İ'],
    ['Z', 'C', 'V', 'B', 'N', 'M', 'Ö', 'Ç'],
  ];

  /// Silme tuşu ikonu (geri ok + çarpı).
  static const _backspaceIcon = 'M21 5H9l-6 7 6 7h12a1 1 0 0 0 1-1V6a1 1 0 0 0-1-1zM17 9.5l-5 5M12 9.5l5 5';

  final Map<String, LetterState> states;
  final ValueChanged<String> onLetter;
  final VoidCallback onEnter, onDelete;

  @override
  Widget build(BuildContext context) {
    final easy = context.easyMode;
    final keyH = easy ? 56.0 : 50.0;
    const gap = 5.0;
    final l = context.l10n;
    Widget row(List<Widget> children) => SizedBox(
      height: keyH,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    List<Widget> letters(List<String> keys) => [
      for (var i = 0; i < keys.length; i++) ...[
        if (i > 0) const SizedBox(width: gap),
        Expanded(flex: 2, child: _Key(label: keys[i], state: states[keys[i]], onTap: () => onLetter(keys[i]))),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row([const Spacer(), const SizedBox(width: gap / 2), ...letters(rows[0]), const SizedBox(width: gap / 2), const Spacer()]),
          const SizedBox(height: 7),
          row(letters(rows[1])),
          const SizedBox(height: 7),
          row([
            Expanded(flex: 3, child: _Key(label: l.gameWordEnter, wide: true, primary: true, onTap: onEnter)),
            const SizedBox(width: gap),
            ...letters(rows[2]),
            const SizedBox(width: gap),
            Expanded(
              flex: 3,
              child: _Key(label: l.gameWordDelete, icon: _backspaceIcon, wide: true, onTap: onDelete),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Tek tuş: ince çerçeveli, yumuşak gölgeli beyaz yüzey; Gir ana eylem renginde, Sil gri. Durum rengi (gölgesiz düz
/// dolgu + şekil işareti) kısa bir geçişle gelir; basılıyken küçülür ve çerçevesi belirginleşir ("Hareketi azalt"ta
/// küçülme ve geçiş yok).
class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap, this.state, this.icon, this.wide = false, this.primary = false});

  final String label;
  final LetterState? state;
  final String? icon;
  final bool wide;

  /// Ana eylem (Gir): CTA rengi.
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final s = state;
    final bg = s != null ? WordColors.fill(p, s) : (primary ? p.cta : (wide ? p.sf2 : p.sf));
    final fg = s != null ? WordColors.text(p, s) : (primary ? p.onCta : p.ink);
    final raised = s == null && !wide;
    final semantic = switch (s) {
      null => label,
      LetterState.hit => l.gameWordKeyHit(label),
      LetterState.present => l.gameWordKeyPresent(label),
      LetterState.absent => l.gameWordKeyAbsent(label),
    };
    const radius = 10.0;
    final shape = BorderRadius.circular(radius);
    final ic = icon;
    final fade = context.reduceMotion ? Duration.zero : AppDurations.fast;
    return Pressable(
      onTap: onTap,
      scale: PressScale.small,
      borderRadius: shape,
      semanticLabel: semantic,
      builder: (context, states) {
        final pressed = states.contains(WidgetState.pressed);
        return ExcludeSemantics(
          child: DecoratedBox(
            // Basılı çerçeve anında gelir (dokunuş kısa); durum rengi alttaki kutuda solarak değişir.
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: pressed ? p.ink.withValues(alpha: .45) : const Color(0x00000000), width: 1.5),
            ),
            child: AnimatedContainer(
              duration: fade,
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: shape,
                border: Border.all(color: s == null && !primary ? p.line : bg),
                boxShadow: raised ? GameSurface.softShadow(p) : const [],
              ),
              child: WordStateDecoration(
                state: s,
                radius: radius,
                animate: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                  child: Center(
                    child: ic != null
                        ? AppIcon(ic, size: 22, color: fg, strokeWidth: 2)
                        : FittedBox(
                            child: AnimatedDefaultTextStyle(
                              duration: fade,
                              style: wide ? AppTypography.body(15, weight: FontWeight.w900, color: fg) : AppTypography.display(19, color: fg, height: 1),
                              child: Text(label, maxLines: 1),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
