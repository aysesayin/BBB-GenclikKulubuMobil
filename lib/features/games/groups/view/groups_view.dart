import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/group_bank.dart';
import '../view_model/groups_view_model.dart';
import '../widgets/group_band.dart';
import '../widgets/groups_board.dart';

export '../widgets/group_band.dart' show GroupBand, groupColor;
export '../widgets/word_tile.dart' show twoLines;

/// Dörtlü Bul — ortak oyun çerçevesinde ([GameScaffold]). Üstte hata hakkı ve ödül çipleri, bulunan gruplar renkli
/// şerit, altta 4 sütun kelime, uyarı hapı ve yan düğmeler; Gönder alt şeritte. Bitince ortak sonuç paneli
/// ([GameResultPanel]).
///
/// "Doğru" şartı (en çok kaç hata) panelden: [GameSettingsController] (kayıtlı değilse varsayılan). Şart oyunun kendi
/// sınırından sıkıysa ve oyun bugünün turundaysa oynarken küçük satırla görünür; 4 grup bulunup şart tutmadıysa sonuç
/// ekranı oyunu kutlar, altında nedenini nazikçe söyler ([GameThresholdNote]).
class GroupsView extends StatelessWidget {
  const GroupsView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => GroupsViewModel(
      repository ?? sl<GamesRepository>(),
      store ?? sl<CacheStore>(),
      threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.groups) : null,
    ),
    child: _Body(game: game, store: store),
  );
}

/// Oyun bugünün Günün Turu'nda mı (tur kayıtlı değilse — testlerde — hayır): şart satırı ve notun metni buna göre.
bool _inTodaysTour() => sl.isRegistered<DailyTourController>() && (sl<DailyTourController>().today?.contains(GameIds.groups) ?? false);

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;
  final _relay = GroupsSubmitRelay();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => mounted ? context.read<GroupsViewModel>().checkDay() : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(context, gameId: GameIds.groups, title: _title(context), steps: _steps(context), store: widget.store),
      );
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameGroups;

  /// "Nasıl oynanır?": ilk açılışta bir kez, sonra "?" düğmesiyle.
  List<GameIntroStep> _steps(BuildContext context) {
    final l = context.l10n;
    return [
      GameIntroStep(icon: GameIcons.groups, text: l.gameGroupsIntro1),
      GameIntroStep(icon: AppIcons.check, text: l.gameGroupsIntro2),
      GameIntroStep(icon: AppIcons.heart, text: l.gameGroupsIntro3, example: const _LevelSwatches()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<GroupsViewModel>();
    return GameScaffold(
      title: _title(context),
      subtitle: dayLabelOf(vm.day, l.localeName),
      onHelp: () => GameIntro.show(context, title: _title(context), steps: _steps(context)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && vm.won, haptic: false)),
      bottomBar: vm.finished
          ? null
          : AppButton(label: l.gameGroupsSubmit, onPressed: vm.canSubmit ? () => unawaited(_relay.submit()) : null),
      // Oyunda kenar boşluğu dar: 4 sütun karo geniş olsun, uzun kelime küçülmeden okunsun.
      padding: vm.finished ? null : const EdgeInsets.fromLTRB(16, 8, 16, 24),
      body: vm.finished
          ? _result(context, vm)
          : GroupsPlaying(vm: vm, reward: widget.game?.earnableReward ?? 0, relay: _relay, inTour: _inTodaysTour()),
    );
  }

  Widget _result(BuildContext context, GroupsViewModel vm) {
    final l = context.l10n;
    const size = GroupBank.groupCount;
    final found = vm.solvedGroups.length;
    // 4 grup bulundu ama hata şartı tutmadı: oyun kutlanır, altında nazik not (turda değilse turdan söz etmez).
    final note = !vm.missedThreshold
        ? null
        : _inTodaysTour()
        ? l.gameGroupsThresholdNoteTour(vm.threshold, vm.mistakes)
        : l.gameGroupsThresholdNote(vm.threshold, vm.mistakes);
    return GameResultPanel(
      success: vm.won,
      headline: vm.won ? l.gameFrameWon : l.gameFrameTryTomorrow,
      caption: vm.won ? l.gameGroupsWonBody(vm.mistakes) : l.gameGroupsLostBody,
      stats: [
        GameStat(label: l.gameFrameStatCorrect, value: '$found/$size', countTo: found, format: (n) => '$n/$size'),
        GameStat(label: l.gameFrameStatMistakes, value: '${vm.mistakes}', countTo: vm.mistakes),
        GameStat.time(label: l.gameFrameStatTime, value: vm.duration),
      ],
      preview: GroupResultBands(vm: vm),
      note: note == null ? null : GameThresholdNote(text: note),
      next: const TourNextButton(gameId: GameIds.groups),
      shareText: l.gameGroupsShareText(dayLabelOf(vm.day, l.localeName), vm.shareGrid),
      game: widget.game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextPuzzleAt,
      clock: () => vm.now,
      onNextDay: vm.checkDay,
    );
  }
}

/// Tanıtımdaki zorluk renkleri: kolaydan (sarı) zora (pembe) dört küçük şerit.
class _LevelSwatches extends StatelessWidget {
  const _LevelSwatches();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < GroupBank.groupCount; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Container(
              width: 28,
              height: 12,
              decoration: BoxDecoration(color: groupColor(p, i), borderRadius: BorderRadius.circular(4)),
            ),
          ],
        ],
      ),
    );
  }
}
