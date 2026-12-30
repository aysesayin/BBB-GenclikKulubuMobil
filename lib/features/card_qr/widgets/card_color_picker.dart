import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/card_palette.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/card_view_model.dart';

/// Kartım'da kartın hemen altındaki "Kart rengi": dokununca kart hemen değişir, seçim hesaba yazılır
/// ([CardViewModel.setColor]). Yazılamazsa eski renk döner ve hata dairelerin altında yazar; seçici o arada ekrandan
/// çıktıysa (liste kaydırıldı, ekran kapandı) snackbar ile bildirilir. Kenar boşluğu içeridedir: kart hizasında başlar.
class CardColorPicker extends StatefulWidget {
  const CardColorPicker({super.key});

  static String nameOf(AppLocalizations l, CardColor c) => switch (c) {
    CardColor.bursa => l.cardColorBursa,
    CardColor.white => l.cardColorWhite,
    CardColor.purple => l.cardColorPurple,
    CardColor.turquoise => l.cardColorTurquoise,
    CardColor.navy => l.cardColorNavy,
    CardColor.coral => l.cardColorCoral,
    CardColor.night => l.cardColorNight,
  };

  @override
  State<CardColorPicker> createState() => _CardColorPickerState();
}

class _CardColorPickerState extends State<CardColorPicker> {
  String? _error;

  Future<void> _select(CardColor color) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (_error != null) setState(() => _error = null);
    final error = await context.read<CardViewModel>().setColor(color);
    if (error == null) return;
    final text = errorMessageFor(l, error);
    if (mounted) {
      setState(() => _error = text);
    } else if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final selected = context.select<CardViewModel, CardColor>((vm) => vm.color);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            // Düğüm yalnız yazıyı kapsar: kartın alt gölgesi satırın sağına taşar, kontrast ölçümü onu yazı sanır.
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                container: true,
                header: true,
                child: Text(l.cardColorTitle, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // Yedi daire kart genişliğine yayılır ve tek satırda kalır: dar telefonda hedef 44'e, kenar boşluğu 6'ya iner.
          // Kolay Mod'da hedef inmez; sığmazsa 4 + 3 dizilir.
          LayoutBuilder(
            builder: (context, c) {
              final count = CardColor.values.length;
              final min = context.easyMode ? context.touchTarget : 44.0;
              final inset = c.maxWidth - 40 >= min * count ? 20.0 : 6.0;
              final width = c.maxWidth - inset * 2;
              final oneRow = width >= min * count;
              final size = oneRow ? (width / count).floorToDouble().clamp(min, 56.0) : min;
              return Padding(
                padding: EdgeInsetsDirectional.only(start: oneRow ? inset : 20, end: oneRow ? inset : 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width: size * (oneRow ? count : (count / 2).ceil()),
                    child: Wrap(
                      children: [
                        for (final c in CardColor.values)
                          _Swatch(color: c, size: size, label: CardColorPicker.nameOf(l, c), selected: c == selected, onTap: () => _select(c)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          if (_error case final e?)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(e, key: const Key('cardColorError'), style: AppTypography.body(13, weight: FontWeight.w800, color: p.errorText)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Renk dairesi: kartın kendi gradyanı; seçiliyse mürekkep halka ve onay işareti.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.size, required this.label, required this.selected, required this.onTap});

  final CardColor color;
  final double size;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final card = color.palette;
    return Pressable(
      key: Key('cardColor-${color.code}'),
      onTap: onTap,
      circle: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: label,
      scale: PressScale.small,
      haptic: PressHaptic.selection,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? p.ink : Colors.transparent, width: 2.5),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: card.gradient(1),
            shape: BoxShape.circle,
            // Daire zeminden ayrılsın: beyaz açık temada, koyu renkler koyu temada kaybolurdu.
            border: Border.all(color: p.borderStrong),
          ),
          child: selected ? Center(child: AppIcon(AppIcons.check, size: size * .42, color: card.on, strokeWidth: 3)) : null,
        ),
      ),
    );
  }
}
