import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/landmarks.dart';
import '../view_model/older_view_model.dart';
import '../widgets/landmark_art.dart';
import '../widgets/landmark_card.dart';
import '../widgets/older_playing.dart';

export '../widgets/landmark_art.dart' show landmarkIcon;
export '../widgets/landmark_card.dart' show landmarkEvent;

/// Hangisi Daha Eski? — oyun çerçevesinde ([GameScaffold]) tam ekran. Üstte seri / en iyi çipleri (ödül varsa ödüle
/// giden parçalı çubuk), ortada çizimli iki kart (üstteki yılı açık, alttaki gizli); kişi eskisine dokunur. Gizli yıl
/// kutusu döner ve yıl sayarak açılır; sonra eskisi yeşil, yanlışta seçilen kırmızı olur (sallanır) ve seri artar.
/// Doğruysa alttaki kart üste kayar, yenisi yandan gelir. Bitince ortak sonuç paneli ([GameResultPanel]): seri, en iyi,
/// süre, son sorunun iki kartı, Günün Turu düğmesi, paylaşım, puan satırı ve yeni sıralamaya kalan süre.
/// "Hareketi azalt"ta (Kolay Mod dahil) her şey son hâliyle hemen gelir.
class OlderView extends StatelessWidget {
  const OlderView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => OlderViewModel(
      repository ?? sl<GamesRepository>(),
      store ?? sl<CacheStore>(),
      // Panelin "doğru" şartı; ayarlar kayıtlı değilse (testler) varsayılan.
      threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.older) : null,
    ),
    child: _Body(game: game, store: store),
  );
}

/// "Nasıl oynanır?" adımları: ilk açılış tanıtımı ve "?" düğmesi.
List<GameIntroStep> _introSteps(AppLocalizations l) => [
  GameIntroStep(icon: landmarkIcon(LandmarkKind.han), text: l.gameOlderIntro1),
  GameIntroStep(icon: AppIcons.calendar, text: l.gameOlderIntro2),
  GameIntroStep(icon: AppIcons.flame, text: l.gameOlderIntro3),
];

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;
  bool _winSent = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => mounted ? context.read<OlderViewModel>().checkDay() : null);
    // İlk açılışta bir kez "Nasıl oynanır?".
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(context, gameId: GameIds.older, title: _title(context), steps: _introSteps(context.l10n), store: widget.store),
      );
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameOlder;

  /// Oyun bugünün Günün Turu'nda (tur kayıtlı değilse — testler — değil).
  static bool get _inTour => sl.isRegistered<DailyTourController>() && (sl<DailyTourController>().today?.contains(GameIds.older) ?? false);

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OlderViewModel>();
    // Son seçimin sonucu (doğru / yanlış, gizli yıl) gösterilirken oyun bitmiş olsa da kartlar ekranda kalır.
    final showResult = vm.finished && !vm.revealing;
    // Kutlama ve kazanma titreşimi yalnız bitiş anında (biten güne yeniden girişte değil).
    final celebrate = showResult && vm.finishedNow && vm.success;
    if (celebrate && !_winSent) {
      _winSent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => GameFeedback.win());
    }
    return GameScaffold(
      title: _title(context),
      subtitle: dayLabelOf(vm.day, context.l10n.localeName),
      onHelp: () => GameIntro.show(context, title: _title(context), steps: _introSteps(context.l10n)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: celebrate, haptic: false)),
      body: showResult
          ? _Result(vm: vm, game: widget.game)
          : OlderPlaying(vm: vm, reward: widget.game?.earnableReward ?? 0, inTour: _inTour),
    );
  }
}

/// Sonuç: ortak panel. Seri, en iyi seri ve süre sayarak gelir; önizlemede son sorunun iki kartı yıllarıyla (eskisi
/// yeşil, yanlışta seçilen kırmızı); seri şartı tutmadıysa nazik not; altında Günün Turu'nun sıradaki oyunu, paylaşım,
/// puan satırı ve geri sayım.
class _Result extends StatelessWidget {
  const _Result({required this.vm, this.game});

  final OlderViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final older = vm.olderCard;
    OlderPhase phaseOf(Landmark x) {
      if (x.id == older.id) return OlderPhase.correct;
      return vm.perfect ? OlderPhase.asking : OlderPhase.wrong;
    }

    return GameResultPanel(
      success: vm.success,
      headline: l.gameOlderOverTitle(vm.streak),
      caption: vm.perfect ? l.gameOlderPerfect : l.gameOlderAnswer(older.name(l.localeName)),
      stats: [
        GameStat(label: l.gameFrameStatStreak, value: '${vm.streak}', countTo: vm.streak),
        GameStat(label: l.gameFrameStatBest, value: '${vm.best}', countTo: vm.best),
        GameStat.time(label: l.gameFrameStatTime, value: vm.elapsed),
      ],
      preview: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in [vm.known, vm.challenger].indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            LandmarkCard(landmark: x, showYear: true, tone: phaseOf(x), interactive: false, compact: true),
          ],
        ],
      ),
      // Şart tutmadıysa nedeni: "Günün Turu için en az 5 seri gerekiyordu, sen 3 seri yaptın."
      note: vm.success ? null : GameThresholdNote(text: l.gameOlderGoalMissed(vm.streak, vm.goal)),
      next: const TourNextButton(gameId: GameIds.older),
      shareText: l.gameOlderShareText(dayLabelOf(vm.day, l.localeName), vm.streak),
      game: game,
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
