import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/game_reward_note.dart';
import '../view_model/where_game_view_model.dart';
import '../widgets/where_map.dart';
import '../widgets/where_parts.dart';

/// Nerede Bu? — fotoğraftaki (yoksa adı verilen) yeri Bursa haritasında işaretle; turlar bitince toplam skor.
class WhereIsItView extends StatelessWidget {
  const WhereIsItView({super.key, this.game, this.repository, this.store, this.showMapTiles = true});

  final Game? game;

  /// Testte sahte depo (verilmezse DI).
  final GamesRepository? repository;

  /// Bugün cevabı görülen turların kaydı; testte bellek içi (verilmezse DI).
  final CacheStore? store;

  /// Testte false: harita karoları ağa gitmez.
  final bool showMapTiles;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => WhereGameViewModel(repository ?? sl<GamesRepository>(), store: store ?? sl<CacheStore>())..load(),
    child: _Body(title: game?.localTitle(context.l10n) ?? context.l10n.gameNameWhereIsIt, showTiles: showMapTiles),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.title, required this.showTiles});

  final String title;
  final bool showTiles;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final vm = context.watch<WhereGameViewModel>();
    final playing = vm.current != null && !vm.finished && vm.state.dataOrNull != null;
    return Scaffold(
      body: Column(
        children: [
          AppBackHeader(
            title: title,
            trailing: [
              if (playing) Text(l.gameWhereRound(vm.index + 1, vm.roundCount), style: AppTypography.number(15, color: p.mut)),
            ],
          ),
          Expanded(
            child: ViewStateBuilder<List<WhereRound>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const Shimmer(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    children: [
                      SkeletonBox(height: 120, radius: 20),
                      SizedBox(height: 14),
                      Expanded(child: SkeletonBox(height: double.infinity, radius: 24)),
                    ],
                  ),
                ),
              ),
              empty: (_) => EmptyState(title: l.gameWhereEmptyTitle, message: l.gameWhereEmptyBody),
              builder: (context, _, {required offline}) => vm.finished
                  ? Stack(
                      children: [
                        WhereResultView(vm: vm),
                        Positioned.fill(child: IgnorePointer(child: CelebrationOverlay(play: vm.success))),
                      ],
                    )
                  : _Play(vm: vm, showTiles: showTiles),
            ),
          ),
        ],
      ),
    );
  }
}

class _Play extends StatelessWidget {
  const _Play({required this.vm, required this.showTiles});

  final WhereGameViewModel vm;
  final bool showTiles;

  @override
  Widget build(BuildContext context) {
    final round = vm.current;
    if (round == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    // Büyük yazıda soru (en çok %38) ve alt çubuk (en çok %45) kendi içinde kayar; harita aradaki alanı hep alır.
    return LayoutBuilder(
      builder: (context, c) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: c.maxHeight * .38),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (vm.practice) ...[const WherePracticeNote(), const SizedBox(height: 10)],
                  WhereQuestionCard(round: round, hintOpen: vm.hintOpen, onShowHint: vm.showHint),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: WhereMap(
                  round: vm.index,
                  guess: vm.guess,
                  answer: vm.currentResult?.answer,
                  answerLabel: l.gameWhereAnswerPin(round.title),
                  onTap: vm.placeGuess,
                  showTiles: showTiles,
                ),
              ),
            ),
          ),
          ColoredBox(
            color: p.bg,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: c.maxHeight * .45),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 14),
                child: WhereActionBar(vm: vm),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
