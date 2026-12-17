import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/word_rules.dart' hide trUpper;
import '../view_model/daily_word_view_model.dart';
import '../widgets/word_keyboard.dart';
import '../widgets/word_tile.dart';

/// Günün Kelimesi — oyun çerçevesinde ([GameScaffold]) tam ekran: ortada ekrana sığan ızgara, altta Türkçe Q klavye.
/// Bitmiş günde ızgaranın yerine çerçevenin sonuç ekranı ([GameResultPanel]) gelir.
class DailyWordView extends StatelessWidget {
  const DailyWordView({super.key, this.game});

  final Game? game;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) => DailyWordViewModel(
      sl<GamesRepository>(),
      sl<CacheStore>(),
      maxGuesses: Provider.of<UiPrefsController>(c, listen: false).easyMode ? WordRules.maxGuessesEasy : WordRules.maxGuesses,
    ),
    child: _DailyWordBody(game: game),
  );
}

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
    final reveal = _revealRow == null ? null : _RevealState(row: _revealRow!, clock: _clock, wave: _wave);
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
      body: showResult ? _result(context, vm) : _Playing(vm: vm, reward: widget.game?.earnableReward ?? 0, reveal: reveal),
    );
  }

  /// Bitmiş gün: çerçevenin sonuç ekranı. Paylaşım metni ve gönderim eskisiyle aynı.
  Widget _result(BuildContext context, DailyWordViewModel vm) {
    final l = context.l10n;
    final won = vm.status == WordStatus.won;
    final max = vm.maxGuesses;
    final ms = vm.durationMs;
    return GameResultPanel(
      success: won,
      headline: won ? l.gameFrameWon : l.gameFrameTryTomorrow,
      caption: won ? l.gameWordWonBody(vm.scoreText) : l.gameWordAnswer(vm.answer),
      stats: [
        GameStat(label: l.gameWordStatGuesses, value: vm.scoreText, countTo: won ? vm.guesses.length : null, format: (n) => '$n/$max'),
        if (ms != null && ms > 0) GameStat.time(label: l.gameFrameStatTime, value: Duration(milliseconds: ms)),
      ],
      preview: GamePopIn(delay: const Duration(milliseconds: 120), from: .96, child: _ResultGrid(vm: vm)),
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

/// Sonuç ekranındaki küçük ızgara (yalnız yapılan tahminler, son renkleriyle).
class _ResultGrid extends StatelessWidget {
  const _ResultGrid({required this.vm});

  final DailyWordViewModel vm;

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < vm.guesses.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            WordRow(row: i + 1, tileSize: 32, gap: 5, letters: vm.guesses[i], states: vm.evaluationOf(i)),
          ],
        ],
      ),
    ),
  );
}

/// Açılmakta olan satır: hangi satır, açılış anından beri geçen süre (ms) ve kazanma dalgası.
class _RevealState {
  const _RevealState({required this.row, required this.clock, required this.wave});

  final int row;
  final Animation<double> clock;
  final bool wave;
}

/// Oyun sürerken: bilgi satırı + ızgara + klavye. Fiziksel klavye de çalışır. Açılış sürerken giriş yok sayılır.
class _Playing extends StatelessWidget {
  const _Playing({required this.vm, required this.reward, this.reveal});

  final DailyWordViewModel vm;
  final int reward;
  final _RevealState? reveal;

  bool get _locked => reveal != null;

  void _letter(String ch) {
    if (_locked) return;
    GameFeedback.select();
    vm.type(ch);
  }

  void _delete() {
    if (!_locked) vm.backspace();
  }

  /// Eksik harfte titreşim + satır sallanır (VM satırın ret sayacını artırır); geçerli tahminde hafif dokunuş.
  void _enter() {
    if (_locked || vm.finished) return;
    vm.current.length == WordRules.length ? GameFeedback.tap() : GameFeedback.wrong();
    unawaited(vm.enter());
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      _enter();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace) {
      _delete();
      return KeyEventResult.handled;
    }
    final ch = e.character;
    if (ch != null && ch.length == 1 && isTurkishLetter(trUpper(ch))) {
      if (!_locked) vm.type(ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final info = AppTypography.body(13, weight: FontWeight.w800, color: p.mut);
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(l.gameWordGuessesLeft(vm.guessesLeft), maxLines: 1, overflow: TextOverflow.ellipsis, style: info),
                  ),
                ),
                if (reward > 0) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l.gameRewardUpTo(Fmt.number(reward)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: info.copyWith(color: p.buanFill),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(child: _Grid(vm: vm, reveal: reveal, notice: vm.notice == WordNotice.tooShort ? l.gameWordTooShort : null)),
          WordKeyboard(
            // Açılan satırın harfleri klavyeye açılış bitince işlenir.
            states: vm.keyStatesOf(reveal?.row ?? vm.guesses.length),
            onLetter: _letter,
            onEnter: _enter,
            onDelete: _delete,
          ),
        ],
      ),
    );
  }
}

/// Satırın yanında beliren uyarı (ör. eksik harf). Kısa solma + kayma ile gelir, bir sonraki tuşla kalkar.
class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduce = context.reduceMotion;
    final t = text;
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : AppDurations.fast,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, -.15), end: Offset.zero).animate(a), child: child),
      ),
      child: t == null
          ? const SizedBox.shrink()
          : Semantics(
              key: ValueKey(t),
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: p.errorSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.error.withValues(alpha: .45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(child: AppIcon(AppIcons.info, size: 18, color: p.errorText, strokeWidth: 2.2)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(t, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.errorText, height: 1.25)),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Ekrana sığan ızgara: kutu boyu hem genişliğe hem yüksekliğe göre hesaplanır.
/// Uyarı yazılan satırın hemen altında (yer yoksa üstünde) belirir; boş satırları örter, harfleri değil.
class _Grid extends StatelessWidget {
  const _Grid({required this.vm, this.reveal, this.notice});

  final DailyWordViewModel vm;
  final _RevealState? reveal;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final rows = vm.maxGuesses;
    final rv = reveal;
    return LayoutBuilder(
      builder: (context, c) {
        const pad = 10.0;
        final w = c.maxWidth - 40;
        final h = c.maxHeight - 2 * pad;
        final gap = (math.min(w, h) * .02).clamp(4.0, 8.0);
        final byW = (w - (WordRules.length - 1) * gap) / WordRules.length;
        final byH = (h - (rows - 1) * gap) / rows;
        final tile = math.max(0.0, math.min(64.0, math.min(byW, byH)));
        if (tile < 8) return Center(child: _Notice(text: notice));
        // Yazılan satırın konumu: sütun dikeyde ortalı.
        final top0 = (c.maxHeight - (rows * tile + (rows - 1) * gap)) / 2;
        final active = math.min(vm.guesses.length, rows - 1);
        final rowTop = top0 + active * (tile + gap);
        final below = c.maxHeight - (rowTop + tile);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var r = 0; r < rows; r++) ...[
                      if (r > 0) SizedBox(height: gap),
                      // Eksik harfle Gir'de yalnız o satır sallanır (tetik satıra özgü: başka satır kıpırdamaz).
                      GameShake(
                        trigger: vm.rejectsOn(r),
                        child: r < vm.guesses.length
                            ? WordRow(
                                row: r + 1,
                                tileSize: tile,
                                gap: gap,
                                letters: vm.guesses[r],
                                states: vm.evaluationOf(r),
                                clock: rv != null && rv.row == r ? rv.clock : null,
                                wave: rv != null && rv.row == r && rv.wave,
                              )
                            : r == vm.guesses.length
                            ? WordRow(row: r + 1, tileSize: tile, gap: gap, letters: vm.current, active: true)
                            : WordRow(row: r + 1, tileSize: tile, gap: gap),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              top: below >= rowTop ? rowTop + tile + gap : null,
              bottom: below >= rowTop ? null : c.maxHeight - rowTop + gap,
              child: Center(child: _Notice(text: notice)),
            ),
          ],
        );
      },
    );
  }
}
