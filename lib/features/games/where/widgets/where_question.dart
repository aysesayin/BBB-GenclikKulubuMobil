import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import 'where_photo.dart';

/// Pratik notu: bugünün yerleri zaten görüldü, bu oyun puan getirmez.
class WherePracticeNote extends StatelessWidget {
  const WherePracticeNote({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: p.purS,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: p.purT.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            AppIcon(AppIcons.info, size: 18, color: p.purT, strokeWidth: 2.6),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l10n.gameWherePracticeNote,
                style: AppTypography.body(13, weight: FontWeight.w800, color: p.purT, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tur sorusu kartı. Fotoğraflı turda fotoğraf (dokununca büyür) ve altında karartma üstünde soru; fotoğrafsız turda
/// iğne rozeti ve "«ad» nerede?". Varsa ipucu: önce "İpucunu göster" düğmesi, açılınca ipucu yazısı (Kolay Mod'da
/// baştan açık). Yerin adı fotoğraflı turda cevaptan sonra tur özetinde görünür.
class WhereQuestionCard extends StatelessWidget {
  const WhereQuestionCard({
    super.key,
    required this.round,
    required this.hintOpen,
    required this.onShowHint,
    this.photoHeight = 150,
  });

  final WhereRound round;
  final bool hintOpen;
  final VoidCallback onShowHint;

  /// Fotoğraf alanının en küçük yüksekliği (ekran boyuna göre).
  final double photoHeight;

  @override
  Widget build(BuildContext context) {
    final url = round.imageUrl;
    if (url != null && url.isNotEmpty) {
      return GameSurface(
        radius: AppRadii.tile,
        clipBehavior: Clip.antiAlias,
        child: WherePhoto(
          url: url,
          heroTag: ('where-photo', round),
          height: photoHeight,
          caption: _PhotoCaption(round: round, hintOpen: hintOpen, onShowHint: onShowHint),
        ),
      );
    }
    return _NameCard(round: round, hintOpen: hintOpen, onShowHint: onShowHint);
  }
}

/// İpucu var ve açık mı (Kolay Mod'da hep açık).
bool _hintVisible(BuildContext context, WhereRound round, bool open) {
  final hint = round.hint;
  return hint != null && hint.isNotEmpty && (open || context.easyMode);
}

bool _hasHint(WhereRound round) => round.hint?.isNotEmpty ?? false;

/// Fotoğrafın üstündeki yazı: soru (başlık), ipucu ya da "İpucunu göster" hapı. Açık renk, koyu karartma üstünde.
class _PhotoCaption extends StatelessWidget {
  const _PhotoCaption({required this.round, required this.hintOpen, required this.onShowHint});

  final WhereRound round;
  final bool hintOpen;
  final VoidCallback onShowHint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fg = WherePhotoCaption.colorOf(p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: Semantics(
            header: true,
            child: Text(l.gameWhereQuestionPhoto, style: AppTypography.display(20, color: fg, height: 1.15)),
          ),
        ),
        if (_hasHint(round)) ...[
          const SizedBox(height: 8),
          if (_hintVisible(context, round, hintOpen))
            IgnorePointer(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l.gameWhereHint(round.hint!),
                  style: AppTypography.body(14, weight: FontWeight.w700, color: fg, height: 1.35),
                ),
              ),
            )
          else
            _HintPill(label: l.gameWhereShowHint, onTap: onShowHint, dark: true),
        ],
      ],
    );
  }
}

/// Fotoğrafsız tur: yumuşak turkuaz kart, solda iğne rozeti, "«ad» nerede?" ve ipucu.
class _NameCard extends StatelessWidget {
  const _NameCard({required this.round, required this.hintOpen, required this.onShowHint});

  final WhereRound round;
  final bool hintOpen;
  final VoidCallback onShowHint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return GameSurface(
      radius: AppRadii.tile,
      color: p.tealS,
      borderColor: p.primary.withValues(alpha: .45),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle, boxShadow: GameSurface.softShadow(p)),
              child: AppIcon(AppIcons.pin, size: 22, color: p.onCta, strokeWidth: 2.4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l.gameWhereQuestionName(round.title),
                    style: AppTypography.display(22, color: p.ink, height: 1.15),
                  ),
                ),
                if (_hasHint(round)) ...[
                  const SizedBox(height: 8),
                  if (_hintVisible(context, round, hintOpen))
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l.gameWhereHint(round.hint!),
                        style: AppTypography.body(14, color: p.ink, height: 1.35),
                      ),
                    )
                  else
                    _HintPill(label: l.gameWhereShowHint, onTap: onShowHint, dark: false),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "İpucunu göster" hapı: ikon + yazı, ≥ 44 px. [dark] → fotoğraf karartması üstünde açık renkli.
class _HintPill extends StatelessWidget {
  const _HintPill({required this.label, required this.onTap, required this.dark});

  final String label;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = dark ? WherePhotoCaption.colorOf(p) : p.teal;
    return Pressable(
      onTap: () {
        GameFeedback.tap();
        onTap();
      },
      scale: PressScale.small,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: dark ? p.onNight.withValues(alpha: .14) : p.sf,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: dark ? p.onNight.withValues(alpha: .6) : p.primary, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(AppIcons.sparkle, size: 16, color: fg, strokeWidth: 2.2),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: AppTypography.body(14, weight: FontWeight.w900, color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
