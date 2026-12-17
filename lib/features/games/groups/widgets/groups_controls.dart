import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/groups_view_model.dart';

/// Karıştır ikonu (çapraz oklar).
const _shuffleIcon = 'M16 3h5v5M4 20 21 3M21 16v5h-5M15 15l6 6M4 4l5 5';

/// Tahminden sonraki uyarı hapı: yanlışta kırmızı (✕), bir eksikte sarı (!), aynı tahminde gri (↻). Aynı uyarı art arda
/// gelse de (iki yanlış) yeniden belirir; yer hep ayrılır ki gelince düğmeler kaymasın.
class GroupsNoticePill extends StatelessWidget {
  const GroupsNoticePill({super.key, required this.notice, required this.mistakes});

  final GroupsNotice? notice;

  /// Uyarının yeniden belirmesi için anahtar parçası.
  final int mistakes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = context.reduceMotion;
    final n = notice;
    final look = switch (n) {
      GroupsNotice.wrong => (l.gameGroupsWrong, p.errorSoft, p.error, p.errorText, AppIcons.close),
      GroupsNotice.oneAway => (l.gameGroupsOneAway, p.warningSoft, p.warning, p.warningText, AppIcons.info),
      GroupsNotice.alreadyTried => (l.gameGroupsAlreadyTried, p.sf2, p.borderStrong, p.ink, AppIcons.refresh),
      null => null,
    };
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: AnimatedSwitcher(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: a.drive(Tween(begin: const Offset(0, .25), end: Offset.zero)), child: child),
          ),
          child: switch (look) {
            null => const SizedBox(key: ValueKey('none'), width: double.infinity),
            (final text, final bg, final border, final fg, final icon) => Center(
              key: ValueKey('$n-$mistakes'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(color: border, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(child: AppIcon(icon, size: 16, color: fg, strokeWidth: 2.6)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(text, textAlign: TextAlign.center, style: AppTypography.body(15, weight: FontWeight.w800, color: fg)),
                    ),
                  ],
                ),
              ),
            ),
          },
        ),
      ),
    );
  }
}

/// Karıştır / Seçimi kaldır (ikonlu). Yan yana sığmıyorsa (dar ekran, büyük yazı) alt alta.
class GroupsSideButtons extends StatelessWidget {
  const GroupsSideButtons({super.key, required this.onShuffle, required this.onClear});

  final VoidCallback onShuffle;
  final VoidCallback? onClear;

  static const _space = 10.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final shuffle = AppButton(
      label: l.gameGroupsShuffle,
      icon: _shuffleIcon,
      size: AppButtonSize.medium,
      variant: AppButtonVariant.outlineInk,
      onPressed: onShuffle,
    );
    final clear = AppButton(
      label: l.gameGroupsClear,
      icon: AppIcons.close,
      size: AppButtonSize.medium,
      variant: AppButtonVariant.outlineInk,
      onPressed: onClear,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final dir = Directionality.of(context);
        double widthOf(String s) {
          final tp = TextPainter(
            text: TextSpan(text: s, style: AppTypography.buttonM),
            textDirection: dir,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final w = tp.width;
          tp.dispose();
          return w;
        }

        // Düğme içi dolgu (2 × 8), çerçeve (2 × 2), ikon ve aralığı (20 + 8), biraz da pay.
        const chrome = 8 * 2 + 2 * 2 + 28 + 8;
        final half = (c.maxWidth - _space) / 2;
        final fits = math.max(widthOf(l.gameGroupsShuffle), widthOf(l.gameGroupsClear)) + chrome <= half;
        return fits
            ? Row(
                children: [
                  Expanded(child: shuffle),
                  const SizedBox(width: _space),
                  Expanded(child: clear),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [shuffle, const SizedBox(height: _space), clear],
              );
      },
    );
  }
}
