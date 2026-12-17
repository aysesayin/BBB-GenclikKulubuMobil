import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/where_game_view_model.dart';
import '../where_scoring.dart';
import 'where_map.dart';
import 'where_parts.dart';

/// Oyun alanı: üstte tur şeridi (Tur 2/5, bölümler, toplam puan; turdaysa altında "Tur için en az 1.500 puan") ve soru kartı (fotoğraf + karartmalı soru ya da yerin
/// adı); ortada kalan alanı dolduran harita; altta yönerge ya da turun sonuç kartı. Büyük yazıda üst bölüm (en çok
/// %34, fotoğraflı turda %38) ve alt bölüm (en çok %30) kendi içinde kayar; harita aradaki alanı hep alır. Ana düğme
/// çerçevenin alt şeridinde.
class WherePlay extends StatelessWidget {
  const WherePlay({super.key, required this.vm, required this.showTiles, required this.misses, this.inTour = false});

  final WhereGameViewModel vm;
  final bool showTiles;

  /// Oyun bugünün Günün Turu'nda: şartın satırı ([GameRuleHint]) görünür.
  final bool inTour;

  /// Puansız tahmin sayısı: değişince harita sallanır.
  final int misses;

  /// Tur geçişi: yeni tur sağdan kayarak, eski tur sola kayarak kaybolur.
  static Widget Function(Widget, Animation<double>) _slide(Key current) => (child, animation) {
    final incoming = child.key == current;
    final offset = Tween(begin: Offset(incoming ? .08 : -.08, 0), end: Offset.zero).animate(animation);
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(position: offset, child: child),
    );
  };

  /// Geçişteki iki çocuk üstten hizalı, tam genişlikte üst üste durur.
  static Widget _stack(Widget? current, List<Widget> previous) =>
      Stack(alignment: Alignment.topCenter, children: [...previous, ?current]);

  @override
  Widget build(BuildContext context) {
    final round = vm.current;
    if (round == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final roundKey = ValueKey(vm.index);
    final result = vm.currentResult;
    final hasPhoto = round.imageUrl?.isNotEmpty ?? false;
    return LayoutBuilder(
      builder: (context, c) => Column(
        children: [
          ConstrainedBox(
            // Fotoğraflı turda soru bölümü biraz daha büyük olabilir; harita her durumda aradaki alanı alır.
            constraints: BoxConstraints(maxHeight: c.maxHeight * (hasPhoto ? .38 : .34)),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WhereRoundProgress(
                    index: vm.index,
                    count: vm.roundCount,
                    revealed: vm.revealed,
                    results: vm.results,
                    total: vm.total,
                  ),
                  // Günün Turu'nun şartı yalnız oyun bugünün turundaysa (pratikte puan istenmez, yazmaz).
                  if (inTour && !vm.practice) ...[const SizedBox(height: 8), _GoalHint(vm: vm)],
                  const SizedBox(height: 12),
                  if (vm.practice) ...[const WherePracticeNote(), const SizedBox(height: 10)],
                  AnimatedSwitcher(
                    duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: _slide(roundKey),
                    layoutBuilder: _stack,
                    child: KeyedSubtree(
                      key: roundKey,
                      child: WhereQuestionCard(
                        round: round,
                        hintOpen: vm.hintOpen,
                        onShowHint: vm.showHint,
                        photoHeight: (c.maxHeight * .24).clamp(96.0, 200.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: GameShake(
              trigger: misses,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    boxShadow: GameSurface.softShadow(p),
                  ),
                  position: DecorationPosition.background,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      // Cevap açılınca çerçeve turun derece renginde.
                      border: Border.all(
                        color: result == null ? p.line : WhereTier.of(result.score).bar(p),
                        width: result == null ? 1 : 2,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      child: WhereMap(
                        round: vm.index,
                        guess: vm.guess,
                        answer: result?.answer,
                        answerLabel: l.gameWhereAnswerPin(round.title),
                        distanceLabel: result == null ? null : whereDistanceText(l, result.meters),
                        onTap: vm.placeGuess,
                        showTiles: showTiles,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: c.maxHeight * .3),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: result == null
                  ? _TapHint(placed: vm.guess != null)
                  : GamePopIn(
                      key: roundKey,
                      child: WhereRoundSummary(result: result),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Günün Turu şartı: "Tur için en az 1.500 puan"; hedefe varınca "Tur hedefi tamam", kalan turların tam puanı da
/// yetmeyecekse çarpı ve "bu sefer yetişemezsin; oyunu yine bitirebilirsin".
class _GoalHint extends StatelessWidget {
  const _GoalHint({required this.vm});

  final WhereGameViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final goal = Fmt.number(vm.goal);
    final reached = vm.total >= vm.goal;
    final out = !reached && vm.total + (vm.roundCount - vm.results.length) * WhereScoring.maxPerRound < vm.goal;
    return GameRuleHint(
      text: reached
          ? l.gameWhereGoalReached(goal)
          : out
          ? l.gameWhereGoalOut(goal)
          : l.gameWhereGoal(goal),
      exceeded: out,
    );
  }
}

/// Harita altındaki yönerge: iğne konmadan önce turkuaz iğne simgesiyle, konunca onay simgesiyle (yazı aynı).
class _TapHint extends StatelessWidget {
  const _TapHint({required this.placed});

  final bool placed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ExcludeSemantics(
          child: AnimatedContainer(
            duration: context.reduceMotion ? Duration.zero : GameSurface.toneDuration,
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: placed ? p.primary : p.tealS, shape: BoxShape.circle),
            child: AppIcon(AppIcons.pin, size: 14, color: placed ? p.onCta : p.teal, strokeWidth: 2.4),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            context.l10n.gameWhereTapToGuess,
            style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.3),
          ),
        ),
      ],
    );
  }
}

/// İlk yükleme: oyunun düzeniyle aynı yerde tur şeridi, bölümler, fotoğraflı soru kartı ve harita.
class WhereSkeleton extends StatelessWidget {
  const WhereSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Shimmer(
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(width: 88, height: 22, radius: 11),
              Spacer(),
              SkeletonBox(width: 92, height: 36, radius: 18),
            ],
          ),
          SizedBox(height: 10),
          SkeletonBox(height: 8, radius: 4),
          SizedBox(height: 12),
          SkeletonBox(height: 140, radius: AppRadii.tile),
          SizedBox(height: 14),
          Expanded(
            child: SkeletonBox(height: double.infinity, radius: AppRadii.card),
          ),
        ],
      ),
    ),
  );
}
