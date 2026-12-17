import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_reward_note.dart';
import '../../widgets/tour_next_button.dart';
import '../view_model/where_game_view_model.dart';
import '../where_scoring.dart';
import '../widgets/where_parts.dart';
import '../widgets/where_play.dart';

/// Nerede Bu? — fotoğraftaki (yoksa adı verilen) yeri Bursa haritasında işaretle; turlar bitince toplam skor.
class WhereIsItView extends StatelessWidget {
  const WhereIsItView({super.key, this.game, this.repository, this.store, this.showMapTiles = true});

  final Game? game;

  /// Testte sahte depo (verilmezse DI).
  final GamesRepository? repository;

  /// Bugün cevabı görülen turların ve "Nasıl oynanır?"ın kaydı; testte bellek içi (verilmezse DI).
  final CacheStore? store;

  /// Testte false: harita karoları ağa gitmez.
  final bool showMapTiles;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => WhereGameViewModel(
      repository ?? sl<GamesRepository>(),
      store: store ?? sl<CacheStore>(),
      // Panelin "doğru" şartı; ayarlar kayıtlı değilse (testler) varsayılan.
      threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.whereIsIt) : null,
    )..load(),
    child: _Body(game: game, store: store, showTiles: showMapTiles),
  );
}

class _Body extends StatefulWidget {
  const _Body({required this.game, required this.store, required this.showTiles});

  final Game? game;
  final CacheStore? store;
  final bool showTiles;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// Puansız (5 km ve ötesi) tahmin sayısı: her artışta harita sallanır.
  int _misses = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(context, gameId: GameIds.whereIsIt, title: _title, steps: whereIntroSteps(context.l10n), store: widget.store),
      );
    });
  }

  String get _title => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameWhereIsIt;

  /// Oyun bugünün Günün Turu'nda (tur kayıtlı değilse — testler — değil).
  bool get _inTour => sl.isRegistered<DailyTourController>() && (sl<DailyTourController>().today?.contains(GameIds.whereIsIt) ?? false);

  /// "Tahmin et": cevabı açar; titreşim tur puanına göre (yarısı ve üstü doğru, puansız yanlış + sallanma).
  void _confirm(WhereGameViewModel vm) {
    vm.confirm();
    final r = vm.currentResult;
    if (r == null) return;
    if (r.score == 0) {
      GameFeedback.wrong();
      setState(() => _misses++);
    } else if (r.score * 2 >= WhereScoring.maxPerRound) {
      GameFeedback.correct();
    } else {
      GameFeedback.select();
    }
  }

  /// "Sonraki tur" / "Sonucu gör": son turda oyun burada biter (kazanma titreşimi yalnız bu an).
  void _next(WhereGameViewModel vm) {
    final wasFinished = vm.finished;
    final pending = vm.next();
    if (!wasFinished && vm.finished && vm.success) GameFeedback.win();
    unawaited(pending);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<WhereGameViewModel>();
    final loaded = vm.state.dataOrNull != null;
    final playing = loaded && !vm.finished && vm.current != null;
    final day = dayLabelOf(vm.day, l.localeName);
    return GameScaffold(
      title: _title,
      subtitle: loaded && day.isNotEmpty ? day : null,
      onHelp: () => GameIntro.show(context, title: _title, steps: whereIntroSteps(l)),
      // Oyunda harita kalan alanı doldurur (kaydırma yok); sonuç paneli kayar.
      scrollable: vm.finished,
      padding: vm.finished ? null : EdgeInsets.zero,
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finished && vm.success, haptic: false)),
      bottomBar: playing ? _action(vm) : null,
      body: vm.finished
          ? _result(vm)
          : ViewStateBuilder<List<WhereRound>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const WhereSkeleton(),
              empty: (_) => EmptyState(title: l.gameWhereEmptyTitle, message: l.gameWhereEmptyBody),
              builder: (context, _, {required offline}) => WherePlay(vm: vm, showTiles: widget.showTiles, misses: _misses, inTour: _inTour),
            ),
    );
  }

  /// Alt şeridin ana düğmesi: onaydan önce "Tahmin et", sonra "Sonraki tur" / "Sonucu gör".
  Widget _action(WhereGameViewModel vm) {
    final l = context.l10n;
    if (!vm.revealed) {
      return AppButton(label: l.gameWhereGuess, icon: AppIcons.pin, onPressed: vm.canConfirm ? () => _confirm(vm) : null);
    }
    return AppButton(
      label: vm.isLastRound ? l.gameWhereSeeResult : l.gameWhereNext,
      trailingIcon: AppIcons.chevronRight,
      onPressed: () => _next(vm),
    );
  }

  Widget _result(WhereGameViewModel vm) {
    final l = context.l10n;
    final official = !vm.practice;
    String distance(int m) => whereDistanceText(l, m);
    return GameResultPanel(
      success: vm.success,
      headline: vm.success ? l.gameFrameWon : l.gameFrameTryTomorrow,
      caption: vm.practice ? l.gameWherePracticeNote : (vm.success ? l.gameWhereSuccess : l.gameWhereTryAgain),
      stats: [
        GameStat(label: l.gameWhereTotal, value: Fmt.number(vm.total), countTo: vm.total),
        if (vm.closestMeters case final m?) GameStat(label: l.gameWhereStatClosest, value: distance(m), countTo: m, format: distance),
        if (vm.averageMeters case final m?) GameStat(label: l.gameWhereStatAverage, value: distance(m), countTo: m, format: distance),
      ],
      preview: WhereRoundList(results: vm.results),
      // Şart tutmadıysa nedeni: "Günün Turu için en az 1.500 puan gerekiyordu, sen 1.200 puan aldın." (pratikte yok).
      note: official && !vm.success ? GameThresholdNote(text: l.gameWhereGoalMissed(Fmt.number(vm.goal), Fmt.number(vm.total))) : null,
      shareText: official ? l.gameWhereShareText(dayLabelOf(vm.day, l.localeName), Fmt.number(vm.total), Fmt.number(vm.maxTotal), vm.shareGrid) : null,
      game: widget.game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: official && vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextRoundsAt,
      now: vm.now,
      onNextDay: vm.restart,
      // Tur düğmesi gizliyken (yüksekliği 0) aradaki 10 px de düşer.
      next: GameGapColumn(
        spacing: 10,
        children: [
          const TourNextButton(gameId: GameIds.whereIsIt),
          // Gönderim başarısızken yeniden oynamak yok: önce panelin "Tekrar dene"si.
          if (!(official && vm.submitFailed))
            AppButton.outline(
              label: vm.restartIsPractice ? l.gameWherePracticeAgain : l.gameWhereAgain,
              icon: AppIcons.refresh,
              onPressed: vm.submitting ? null : vm.restart,
            ),
        ],
      ),
    );
  }
}
