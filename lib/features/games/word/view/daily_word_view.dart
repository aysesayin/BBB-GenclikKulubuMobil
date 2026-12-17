import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/haptics.dart' show MotionX;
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
import '../data/word_rules.dart' hide trUpper;
import '../view_model/daily_word_view_model.dart';
import '../widgets/word_board.dart';
import '../widgets/word_tile.dart';

/// Günün Kelimesi — oyun çerçevesinde ([GameScaffold]) tam ekran: ortada ekrana sığan ızgara, altta Türkçe Q klavye.
/// Bitmiş günde ızgaranın yerine çerçevenin sonuç ekranı ([GameResultPanel]) gelir.
///
/// "Doğru" şartı (en çok kaç tahmin) panelden: [GameSettingsController] (kayıtlı değilse varsayılan). Oyun bugünün
/// turundaysa ve şart hak sayısından azsa oynarken küçük satırla görünür; kelime şarttan sonra bulunursa sonuç ekranı
/// oyunu kutlar, altında nedenini nazikçe söyler ([GameThresholdNote]).
class DailyWordView extends StatelessWidget {
  const DailyWordView({super.key, this.game});

  final Game? game;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) => DailyWordViewModel(
      sl<GamesRepository>(),
      sl<CacheStore>(),
      maxGuesses: Provider.of<UiPrefsController>(c, listen: false).easyMode ? WordRules.maxGuessesEasy : WordRules.maxGuesses,
      threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.dailyWord) : null,
    ),
    child: _DailyWordBody(game: game),
  );
}

/// Oyun bugünün Günün Turu'nda mı (tur kayıtlı değilse — testlerde — hayır): şart satırı ve notun metni buna göre.
bool _inTodaysTour(String gameId) => sl.isRegistered<DailyTourController>() && (sl<DailyTourController>().today?.contains(gameId) ?? false);

class _DailyWordBody extends StatefulWidget {
  const _DailyWordBody({this.game});

  final Game? game;

  @override
  State<_DailyWordBody> createState() => _DailyWordBodyState();
}

/// Gün denetimi hem oyun sürerken hem sonuç ekranında çalışır: gece yarısı ya da uygulamaya dönünce yeni güne geçilir.
///
/// Yeni tahmin gelince satırın açılışını da burası yürütür: kutular sırayla döner, kazanınca satır dalgalanır (kazanma
/// titreşimi dalgayla gelir); bu sürede giriş kapalıdır, klavye renkleri açılış bitince gelir, sonuç ekranı da ancak o
/// zaman açılır. "Hareketi azalt"ta açılış yoktur, son hâl hemen görünür.
class _DailyWordBodyState extends State<_DailyWordBody> with SingleTickerProviderStateMixin {
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  late final DailyWordViewModel _vm;
  late final AnimationController _seq = AnimationController(vsync: this);
  Animation<double> _clock = const AlwaysStoppedAnimation<double>(0);
  late String _day;
  late int _shown;
  int? _revealRow;
  bool _wave = false;
  bool _winPending = false;
  bool _reduce = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _checkDay());
    _lifecycle = AppLifecycleListener(onResume: _checkDay);
    _vm = context.read<DailyWordViewModel>()..addListener(_onVm);
    _day = _vm.day;
    _shown = _vm.guesses.length;
    _seq
      ..addListener(_onTick)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) setState(() => _revealRow = null);
      });
    // İlk açılışta "Nasıl oynanır?" bir kez.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(GameIntro.maybeShowOnce(context, gameId: _vm.gameId, title: _title(context), steps: _steps(context)));
    });
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameDailyWord;

  /// Tanıtım ve "?" aynı adımları gösterir: amaç, renkler (örnek kutularla), her gün yeni kelime.
  List<GameIntroStep> _steps(BuildContext context) {
    final l = context.l10n;
    return [
      GameIntroStep(icon: GameIcons.word, text: l.gameWordIntroGoal(_vm.maxGuesses)),
      GameIntroStep(
        icon: AppIcons.sparkle,
        text: l.gameWordIntroColors,
        // Üç örnek kutu yan yana; dar ekranda / büyük yazıda alt alta iner.
        example: Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            WordLegendChip(letter: 'K', state: LetterState.hit, text: l.gameWordLegendHit),
            WordLegendChip(letter: 'A', state: LetterState.present, text: l.gameWordLegendPresent),
            WordLegendChip(letter: 'Z', state: LetterState.absent, text: l.gameWordLegendAbsent),
          ],
        ),
      ),
      GameIntroStep(icon: AppIcons.calendar, text: l.gameWordIntroDaily),
    ];
  }

  void _checkDay() {
    if (mounted) _vm.checkDay();
  }

  /// Tahmin sayısı bir arttıysa o satırın açılışını başlatır; gün değiştiyse ya da birden çok satır geldiyse durdurur.
  void _onVm() {
    if (!mounted) return;
    final n = _vm.guesses.length;
    if (_vm.day != _day) {
      _day = _vm.day;
      _shown = n;
      _stopReveal();
      return;
    }
    if (n == _shown) return;
    final row = _shown;
    final single = n == _shown + 1;
    _shown = n;
    // Kazanma titreşimi yalnız bu oturumda bitince (yeniden açılışta değil).
    final wonNow = _vm.status == WordStatus.won && _vm.finishedNow;
    if (!single || _reduce) {
      _stopReveal();
      if (single && wonNow) GameFeedback.win();
      return;
    }
    final total = switch (_vm.status) {
      WordStatus.won => WordReveal.wonTotal,
      WordStatus.lost => WordReveal.lostTotal,
      WordStatus.playing => WordReveal.reveal,
    };
    _seq.duration = Duration(milliseconds: total);
    _clock = _seq.drive(Tween<double>(begin: 0, end: total.toDouble()));
    _winPending = wonNow;
    setState(() {
      _revealRow = row;
      _wave = _vm.status == WordStatus.won;
    });
    _seq.forward(from: 0);
  }

  /// Dalga başlarken kazanma titreşimi.
  void _onTick() {
    if (_winPending && _clock.value >= WordReveal.waveStart) {
      _winPending = false;
      GameFeedback.win();
    }
  }

  void _stopReveal() {
    _seq.stop();
    _winPending = false;
    if (_revealRow != null) setState(() => _revealRow = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    _vm.removeListener(_onVm);
    _seq.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DailyWordViewModel>();
    _reduce = context.reduceMotion;
    if (_reduce && _revealRow != null) {
      // Açılış sürerken "Hareketi azalt" açıldı: son hâle atla.
      _seq.stop();
      _revealRow = null;
      if (_winPending) {
        _winPending = false;
        GameFeedback.win();
      }
    }
    final reveal = _revealRow == null ? null : WordRevealState(row: _revealRow!, clock: _clock, wave: _wave);
    final showResult = vm.finished && reveal == null;
    final title = _title(context);
    return GameScaffold(
      title: title,
      subtitle: dayLabelOf(vm.day, context.l10n.localeName),
      onHelp: () => GameIntro.show(context, title: title, steps: _steps(context)),
      // Oyunda ızgara + klavye ekrana sığdırılır (kaydırma yok); sonuç ekranı kayar.
      scrollable: showResult,
      padding: showResult ? null : const EdgeInsets.only(bottom: 10),
      overlay: IgnorePointer(child: CelebrationOverlay(play: showResult && vm.finishedNow && vm.status == WordStatus.won, haptic: false)),
      body: showResult
          ? _result(context, vm)
          : WordPlaying(vm: vm, reward: widget.game?.earnableReward ?? 0, reveal: reveal, inTour: _inTodaysTour(vm.gameId)),
    );
  }

  /// Bitmiş gün: çerçevenin sonuç ekranı. Paylaşım metni ve gönderim eskisiyle aynı. Kelime bulunduysa oyun kutlanır;
  /// tur şartından sonra bulunduysa altında nazik not (turda değilse turdan söz etmez).
  Widget _result(BuildContext context, DailyWordViewModel vm) {
    final l = context.l10n;
    final won = vm.status == WordStatus.won;
    final max = vm.maxGuesses;
    final ms = vm.durationMs;
    final used = vm.guesses.length;
    final note = !vm.missedThreshold
        ? null
        : _inTodaysTour(vm.gameId)
        ? l.gameWordThresholdNoteTour(vm.threshold, used)
        : l.gameWordThresholdNote(vm.threshold, used);
    return GameResultPanel(
      success: won,
      headline: won ? l.gameFrameWon : l.gameFrameTryTomorrow,
      caption: won ? l.gameWordWonBody(vm.scoreText) : l.gameWordAnswer(vm.answer),
      stats: [
        GameStat(label: l.gameWordStatGuesses, value: vm.scoreText, countTo: won ? vm.guesses.length : null, format: (n) => '$n/$max'),
        if (ms != null && ms > 0) GameStat.time(label: l.gameFrameStatTime, value: Duration(milliseconds: ms)),
      ],
      preview: GamePopIn(delay: const Duration(milliseconds: 120), from: .96, child: _ResultGrid(vm: vm)),
      note: note == null ? null : GameThresholdNote(text: note),
      next: TourNextButton(gameId: vm.gameId),
      shareText: l.gameWordShareText(dayLabelOf(vm.day, l.localeName), vm.scoreText, vm.shareGrid),
      game: widget.game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextWordTime,
      now: vm.now,
      onNextDay: vm.checkDay,
    );
  }
}

/// Sonuç ekranındaki küçük ızgara (yalnız yapılan tahminler, son renkleriyle): ortalı, ince çerçeveli kartta.
class _ResultGrid extends StatelessWidget {
  const _ResultGrid({required this.vm});

  final DailyWordViewModel vm;

  @override
  Widget build(BuildContext context) => Center(
    child: GameSurface(
      radius: AppRadii.lg,
      padding: const EdgeInsets.all(16),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < vm.guesses.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              WordRow(row: i + 1, tileSize: 34, gap: 6, letters: vm.guesses[i], states: vm.evaluationOf(i)),
            ],
          ],
        ),
      ),
    ),
  );
}
