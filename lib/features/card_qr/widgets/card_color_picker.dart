import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/card_palette.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/card_view_model.dart';

/// Kartım › "Kart bilgileri" › "Kart rengi": dokununca kart hemen değişir, seçim hesaba yazılır
/// ([CardViewModel.setColor]). Yazılamazsa eski renk döner ve hata dairelerin altında yazar (snackbar alt sayfanın
/// arkasında kalırdı); sayfa o arada kapandıysa snackbar ile bildirilir.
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
            padding: const EdgeInsetsDirectional.only(start: 4),
            child: Semantics(
              container: true,
              header: true,
              child: Text(l.cardColorTitle, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
            ),
          ),
          const SizedBox(height: 8),
          // Yedi daire dar telefonda da tek satıra sığsın: hedef gerekirse 44'e iner (Kolay Mod'da inmez, alt satıra geçer).
          LayoutBuilder(
            builder: (context, c) {
              final target = context.touchTarget;
              final size = context.easyMode ? target : (c.maxWidth / CardColor.values.length).floorToDouble().clamp(44.0, target);
              return Wrap(
                runSpacing: 4,
                children: [
                  for (final c in CardColor.values)
                    _Swatch(color: c, size: size, label: CardColorPicker.nameOf(l, c), selected: c == selected, onTap: () => _select(c)),
                ],
              );
            },
          ),
          if (_error case final e?)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, top: 8),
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
