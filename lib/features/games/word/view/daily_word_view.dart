import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/game_reward_note.dart';
import '../data/word_rules.dart' hide trUpper;
import '../view_model/daily_word_view_model.dart';
import '../widgets/word_keyboard.dart';
import '../widgets/word_tile.dart';

/// Günün Kelimesi — tam ekran. Üstte başlık, ortada ekrana sığan ızgara, altta Türkçe Q klavye.
/// Bitmiş günde ızgara yerine sonuç (puan satırı, paylaşım, yeni kelimeye kalan süre) gösterilir.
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
class _DailyWordBodyState extends State<_DailyWordBody> {
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _checkDay());
    _lifecycle = AppLifecycleListener(onResume: _checkDay);
  }

  void _checkDay() {
    if (mounted) context.read<DailyWordViewModel>().checkDay();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<DailyWordViewModel>();
    final title = game?.localTitle(l) ?? l.gameNameDailyWord;
    final header = AppBackHeader(
      title: title,
      titleSize: 24,
      trailing: [
        AppIconButton(icon: AppIcons.question, semanticLabel: l.gameWordHelpTitle, color: p.ink, onPressed: () => _showHelp(context, vm.maxGuesses)),
      ],
    );
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(child: vm.finished ? _ResultPanel(vm: vm) : _Playing(vm: vm, reward: game?.earnableReward ?? 0)),
            ],
          ),
          Positioned.fill(child: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && vm.status == WordStatus.won))),
        ],
      ),
    );
  }

  static Future<void> _showHelp(BuildContext context, int max) => AppSheet.show<void>(
    context,
    builder: (c) {
      final p = c.palette;
      final l = c.l10n;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.gameWordHelpTitle, style: AppTypography.display(22, color: p.ink))),
          const SizedBox(height: 10),
          Text(l.gameWordHelpBody(max), style: AppTypography.body(15, color: p.ink, height: 1.4)),
          const SizedBox(height: 16),
          WordLegendRow(letter: 'K', state: LetterState.hit, text: l.gameWordLegendHit),
          const SizedBox(height: 10),
          WordLegendRow(letter: 'A', state: LetterState.present, text: l.gameWordLegendPresent),
          const SizedBox(height: 10),
          WordLegendRow(letter: 'Z', state: LetterState.absent, text: l.gameWordLegendAbsent),
          const SizedBox(height: 18),
          AppButton(label: l.commonClose, size: AppButtonSize.medium, onPressed: () => Navigator.of(c).pop()),
        ],
      );
    },
  );
}

/// Oyun sürerken: bilgi satırı + ızgara + klavye. Fiziksel klavye de çalışır.
class _Playing extends StatelessWidget {
  const _Playing({required this.vm, required this.reward});

  final DailyWordViewModel vm;
  final int reward;

  void _letter(String ch) {
    Haptics.selection();
    vm.type(ch);
  }

  Future<void> _enter() async {
    final ok = await vm.enter();
    if (!ok) {
      Haptics.error();
    } else if (vm.status == WordStatus.won) {
      Haptics.medium();
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      _enter();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace) {
      vm.backspace();
      return KeyEventResult.handled;
    }
    final ch = e.character;
    if (ch != null && ch.length == 1 && isTurkishLetter(trUpper(ch))) {
      vm.type(ch);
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
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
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
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _Grid(vm: vm)),
                if (vm.notice == WordNotice.tooShort)
                  Positioned(
                    top: 4,
                    left: 20,
                    right: 20,
                    child: Center(child: _Toast(text: l.gameWordTooShort)),
                  ),
              ],
            ),
          ),
          WordKeyboard(states: vm.keyStates, onLetter: _letter, onEnter: _enter, onDelete: vm.backspace),
          SizedBox(height: MediaQuery.paddingOf(context).bottom + 10),
        ],
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(14)),
        child: Text(text, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.bg)),
      ),
    );
  }
}

/// Ekrana sığan ızgara: kutu boyu hem genişliğe hem yüksekliğe göre hesaplanır.
class _Grid extends StatelessWidget {
  const _Grid({required this.vm});

  final DailyWordViewModel vm;

  @override
  Widget build(BuildContext context) {
    final rows = vm.maxGuesses;
    return LayoutBuilder(
      builder: (context, c) {
        const pad = 10.0;
        final w = c.maxWidth - 40;
        final h = c.maxHeight - 2 * pad;
        final gap = (math.min(w, h) * .02).clamp(4.0, 8.0);
        final byW = (w - (WordRules.length - 1) * gap) / WordRules.length;
        final byH = (h - (rows - 1) * gap) / rows;
        final tile = math.max(0.0, math.min(64.0, math.min(byW, byH)));
        if (tile < 8) return const SizedBox.shrink();
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var r = 0; r < rows; r++) ...[
                if (r > 0) SizedBox(height: gap),
                if (r < vm.guesses.length)
                  WordRow(row: r + 1, tileSize: tile, gap: gap, letters: vm.guesses[r], states: vm.evaluationOf(r))
                else if (r == vm.guesses.length)
                  WordRow(row: r + 1, tileSize: tile, gap: gap, letters: vm.current, active: true)
                else
                  WordRow(row: r + 1, tileSize: tile, gap: gap),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Bitmiş gün: başlık, (kaybettiyse) kelime, ızgara, puan satırı / yeniden dene, kalan süre ve paylaşım.
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.vm});

  final DailyWordViewModel vm;

  Future<void> _share(BuildContext context) async {
    final l = context.l10n;
    final d = vm.day.split('-');
    final date = d.length == 3 ? '${d[2]}.${d[1]}.${d[0]}' : vm.day;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: l.gameWordShareText(date, vm.scoreText, vm.shareGrid),
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final won = vm.status == WordStatus.won;
    final r = vm.result;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(won ? l.gameWordWonTitle : l.gameWordLostTitle, textAlign: TextAlign.center, style: AppTypography.display(28, color: p.ink)),
          ),
          const SizedBox(height: 8),
          Text(
            won ? l.gameWordWonBody(vm.scoreText) : l.gameWordLostBody,
            textAlign: TextAlign.center,
            style: AppTypography.body(15, color: p.mut, height: 1.4),
          ),
          if (!won) ...[
            const SizedBox(height: 12),
            Semantics(
              label: l.gameWordAnswer(vm.answer),
              excludeSemantics: true,
              child: Center(
                child: FittedBox(
                  child: WordRow(row: 0, tileSize: 48, gap: 6, letters: vm.answer, states: List.filled(WordRules.length, LetterState.hit)),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Center(
            child: FittedBox(
              child: Column(
                children: [
                  for (var i = 0; i < vm.guesses.length; i++) ...[
                    if (i > 0) const SizedBox(height: 5),
                    WordRow(row: i + 1, tileSize: 34, gap: 5, letters: vm.guesses[i], states: vm.evaluationOf(i)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (vm.submitting)
            Semantics(
              liveRegion: true,
              child: Text(l.gameWordSending, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
            )
          else if (r != null)
            GameRewardNote(result: r)
          else if (vm.submitFailed) ...[
            Semantics(
              liveRegion: true,
              child: Text(l.gameWordSendFailed, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.errorText, height: 1.35)),
            ),
            const SizedBox(height: 10),
            AppButton(label: l.commonRetry, size: AppButtonSize.medium, onPressed: vm.retrySubmit),
          ],
          const SizedBox(height: 16),
          _Countdown(vm: vm),
          const SizedBox(height: 16),
          Builder(
            builder: (c) => AppButton.outline(label: l.gameWordShare, icon: AppIcons.share, onPressed: () => _share(c)),
          ),
        ],
      ),
    );
  }
}

/// Yeni kelimeye kalan süre (saniyede bir). Gece yarısı gelince VM yeni güne geçer (denetim üst gövdede de çalışır).
class _Countdown extends StatefulWidget {
  const _Countdown({required this.vm});

  final DailyWordViewModel vm;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!widget.vm.now.isBefore(widget.vm.nextWordTime)) {
        widget.vm.checkDay();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String _fmt(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(s ~/ 3600)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final left = widget.vm.nextWordTime.difference(widget.vm.now);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          AppIcon(AppIcons.clock, size: 20, color: p.mut),
          const SizedBox(width: 10),
          Expanded(
            child: Text(context.l10n.gameWordNextIn(_fmt(left)), style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink)),
          ),
        ],
      ),
    );
  }
}
