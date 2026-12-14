import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/game_reward_note.dart';
import '../view_model/where_game_view_model.dart';
import '../where_scoring.dart';

/// Uzaklık metni: 1 km altı metre, 10 km altı bir ondalıklı km, üstü tam km.
String whereDistanceText(AppLocalizations l, int meters) {
  if (meters < 1000) return l.gameWhereMeters(Fmt.number(meters));
  final num km = meters < 10000 ? (meters / 100).round() / 10 : (meters / 1000).round();
  return l.gameWhereKilometers(Fmt.number(km));
}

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
        decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            AppIcon(AppIcons.info, size: 18, color: p.purT, strokeWidth: 2.6),
            const SizedBox(width: 10),
            Expanded(
              child: Text(context.l10n.gameWherePracticeNote, style: AppTypography.body(13, weight: FontWeight.w800, color: p.purT, height: 1.3)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tur sorusu: fotoğraf (ad cevaptan sonra) ya da "«ad» nerede?"; varsa ipucu (Kolay Mod'da baştan açık).
class WhereQuestionCard extends StatelessWidget {
  const WhereQuestionCard({super.key, required this.round, required this.hintOpen, required this.onShowHint});

  final WhereRound round;
  final bool hintOpen;
  final VoidCallback onShowHint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final url = round.imageUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    final hint = round.hint;
    final hasHint = hint != null && hint.isNotEmpty;
    final showHint = hasHint && (hintOpen || context.easyMode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasPhoto) ...[
          Semantics(
            image: true,
            label: l.gameWherePhotoLabel,
            excludeSemantics: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: CachedNetworkImage(
                imageUrl: url,
                height: 150,
                fit: BoxFit.cover,
                memCacheWidth: imageCacheWidth(context, height: 150),
                placeholder: (_, _) => ColoredBox(color: p.sf2),
                errorWidget: (_, _, _) => ColoredBox(
                  color: p.sf2,
                  child: Center(child: AppIcon(AppIcons.camera, size: 32, color: p.mut)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Semantics(
          header: true,
          child: Text(
            hasPhoto ? l.gameWhereQuestionPhoto : l.gameWhereQuestionName(round.title),
            style: AppTypography.display(hasPhoto ? 19 : 22, color: p.ink, height: 1.2),
          ),
        ),
        if (hasHint) ...[
          const SizedBox(height: 6),
          if (showHint)
            Semantics(
              liveRegion: true,
              child: Text(l.gameWhereHint(hint), style: AppTypography.body(14, color: p.mut, height: 1.35)),
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.text(
                label: l.gameWhereShowHint,
                icon: AppIcons.info,
                size: AppButtonSize.small,
                expand: false,
                onPressed: onShowHint,
              ),
            ),
        ],
      ],
    );
  }
}

/// Alt çubuk: onaydan önce "Tahmin et", sonra yerin adı + uzaklık + tur puanı ve "Sonraki tur".
class WhereActionBar extends StatelessWidget {
  const WhereActionBar({super.key, required this.vm});

  final WhereGameViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = vm.currentResult;
    if (r == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (vm.guess == null) ...[
            Text(l.gameWhereTapToGuess, textAlign: TextAlign.center, style: AppTypography.body(14, color: p.mut, height: 1.3)),
            const SizedBox(height: 8),
          ],
          AppButton(label: l.gameWhereGuess, icon: AppIcons.pin, onPressed: vm.canConfirm ? vm.confirm : null),
        ],
      );
    }
    final distance = l.gameWhereDistance(whereDistanceText(l, r.meters));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.round.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(18, color: p.ink, height: 1.15),
              ),
              const SizedBox(height: 2),
              // Dar ekranda/büyük yazıda puan alt satıra iner.
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    r.score == WhereScoring.maxPerRound ? '${l.gameWhereBullseye} $distance' : distance,
                    style: AppTypography.body(14, color: p.mut, height: 1.3),
                  ),
                  Text(
                    l.gameWherePoints(Fmt.signed(r.score)),
                    style: AppTypography.number(18, color: r.score > 0 ? p.successText : p.mut),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppButton(
          label: vm.isLastRound ? l.gameWhereSeeResult : l.gameWhereNext,
          trailingIcon: AppIcons.chevronRight,
          onPressed: vm.next,
        ),
      ],
    );
  }
}

/// Oyun sonu: toplam skor, tur özetleri, BU'AN satırı (pratikte not), yeniden dene / tekrar oyna (pratik yap).
class WhereResultView extends StatelessWidget {
  const WhereResultView({super.key, required this.vm});

  final WhereGameViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Center(child: Mascot(mood: vm.success ? MascotMood.celebrate : MascotMood.happy, size: 110)),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.gameWhereTotal, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
              Text(Fmt.number(vm.total), textAlign: TextAlign.center, style: AppTypography.number(48, color: p.ink)),
              Text(l.gameWhereOutOf(Fmt.number(vm.maxTotal)), textAlign: TextAlign.center, style: AppTypography.body(14, color: p.mut)),
              const SizedBox(height: 8),
              Text(
                vm.success ? l.gameWhereSuccess : l.gameWhereTryAgain,
                textAlign: TextAlign.center,
                style: AppTypography.display(19, color: p.ink, height: 1.2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(l.gameWhereRoundsTitle, style: AppTypography.sectionTitle.copyWith(color: p.ink)),
        ),
        const SizedBox(height: 8),
        for (final (i, r) in vm.results.indexed) ...[
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Text('${i + 1}', style: AppTypography.number(18, color: p.mut)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.gameWhereRoundLine(r.round.title, whereDistanceText(l, r.meters)),
                    style: AppTypography.body(14, color: p.ink, height: 1.3),
                  ),
                ),
                const SizedBox(width: 8),
                Text(Fmt.number(r.score), style: AppTypography.number(16, color: r.score > 0 ? p.successText : p.mut)),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 10),
        if (vm.submitting)
          Semantics(
            liveRegion: true,
            child: Text(l.commonLoading, textAlign: TextAlign.center, style: AppTypography.body(14, color: p.mut)),
          ),
        if (vm.practice) const WherePracticeNote() else if (vm.result case final r?) GameRewardNote(result: r),
        const SizedBox(height: 14),
        if (vm.submitFailed && !vm.practice)
          AppButton(label: l.commonRetry, icon: AppIcons.refresh, onPressed: vm.retrySubmit)
        else
          AppButton(
            label: vm.restartIsPractice ? l.gameWherePracticeAgain : l.gameWhereAgain,
            icon: AppIcons.refresh,
            onPressed: vm.submitting ? null : vm.restart,
          ),
      ],
    );
  }
}
