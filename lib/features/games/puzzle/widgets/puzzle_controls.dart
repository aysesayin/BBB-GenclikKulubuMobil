import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/puzzle_view_model.dart';
import 'puzzle_motion.dart';
import 'puzzle_picture.dart';

/// Alt şerit: solda örnek resim (küçük, çerçeveli), sağda "Göz at" düğmesi. İkisi de "resmin tamamı" ile ilgili.
class PuzzleBottomBar extends StatelessWidget {
  const PuzzleBottomBar({
    super.key,
    required this.vm,
    required this.canPeek,
    required this.peeking,
    required this.onPeek,
  });

  final PuzzleViewModel vm;
  final bool canPeek, peeking;
  final ValueChanged<bool> onPeek;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Row(
      children: [
        if (!vm.loadingPhoto) ...[
          Semantics(
            image: true,
            label: l.gamePuzzleReference,
            child: SizedBox.square(
              dimension: 52,
              child: GameSurface(
                radius: 14,
                clipBehavior: Clip.antiAlias,
                child: PuzzlePicture(photo: vm.photo, scene: vm.scene, side: 52),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: PuzzlePeekButton(enabled: canPeek, active: peeking, onChanged: onPeek),
        ),
      ],
    );
  }
}

/// "Göz at": basılı tuttukça tahtanın üstünde resmin tamamı belirir; bırakınca kaybolur. Hamle sayılmaz. Ekran
/// okuyucuda dokunuş aç/kapa yapar (basılı tutmak orada zor). Basılıyken dolgulu (CTA rengi), değilken çerçeveli.
class PuzzlePeekButton extends StatelessWidget {
  const PuzzlePeekButton({super.key, required this.enabled, required this.active, required this.onChanged});

  final bool enabled, active;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fg = active ? p.onCta : p.ink;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final dur = reduce ? Duration.zero : PuzzleMotion.peek;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      toggled: active,
      label: l.gamePuzzlePeek,
      hint: l.gamePuzzlePeekHint,
      onTap: enabled ? () => onChanged(!active) : null,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: enabled
            ? (_) {
                GameFeedback.tap();
                onChanged(true);
              }
            : null,
        onPointerUp: (_) => onChanged(false),
        onPointerCancel: (_) => onChanged(false),
        child: AnimatedOpacity(
          opacity: enabled ? 1 : .45,
          duration: dur,
          child: AnimatedScale(
            scale: active ? .97 : 1,
            duration: dur,
            child: AnimatedContainer(
              duration: dur,
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: active ? p.cta : p.sf,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(color: active ? p.cta : p.borderStrong, width: 1.5),
                boxShadow: active ? const [] : GameSurface.softShadow(p),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(puzzleEyeIcon, size: 20, color: active ? fg : p.teal, strokeWidth: 2.4),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(l.gamePuzzlePeek, style: AppTypography.buttonM.copyWith(color: fg)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
