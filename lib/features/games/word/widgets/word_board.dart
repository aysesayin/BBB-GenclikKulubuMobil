import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/word_rules.dart' hide trUpper;
import '../view_model/daily_word_view_model.dart';
import 'word_keyboard.dart';
import 'word_tile.dart';

/// Açılmakta olan satır: hangi satır, açılış anından beri geçen süre (ms) ve kazanma dalgası.
class WordRevealState {
  const WordRevealState({required this.row, required this.clock, required this.wave});

  final int row;
  final Animation<double> clock;
  final bool wave;
}

/// Oyun sürerken: üstte hak ve ödül çipleri + ızgara + klavye. Fiziksel klavye de çalışır. Açılış sürerken giriş yok
/// sayılır.
///
/// Oyun bugünün turundaysa ([inTour]) ve tur şartı hak sayısından azsa (panelde düşürüldü ya da Kolay Mod 8 hak) çiplerin
/// altında küçük şart satırı ([GameRuleHint]): "Tur için en çok 4 tahminde bul"; hak tükendiyse sınırın geçildiğini söyler.
class WordPlaying extends StatelessWidget {
  const WordPlaying({super.key, required this.vm, required this.reward, this.reveal, this.inTour = false});

  final DailyWordViewModel vm;
  final int reward;
  final WordRevealState? reveal;

  /// Oyun bugünün Günün Turu'nda: şart satırı yalnız o zaman.
  final bool inTour;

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

  /// Tur şartı satırının metni; gösterilmeyecekse null.
  String? _rule(AppLocalizations l) {
    if (!inTour || vm.threshold >= vm.maxGuesses) return null;
    return vm.overThreshold ? l.gameWordRuleExceeded : l.gameWordRuleHint(vm.threshold);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final left = vm.guessesLeft;
    final rule = _rule(l);
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            // Izgara + klavye ekrana sığmalı: çiplerin ve şart satırının yazısı en çok 1,6 kat büyür.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GameStatBar(
                    children: [
                      Semantics(
                        container: true,
                        liveRegion: true,
                        label: l.gameWordGuessesLeft(left),
                        excludeSemantics: true,
                        child: GameStatChip(icon: AppIcons.heart, color: p.pinkT, value: '$left', label: l.gameWordChipLeft, alert: left == 1),
                      ),
                      if (reward > 0)
                        GameStatChip(
                          icon: AppIcons.gift,
                          color: p.buanFill,
                          value: Fmt.signed(reward),
                          label: l.tabBuan,
                          semanticLabel: l.gameRewardUpTo(Fmt.number(reward)),
                        ),
                    ],
                  ),
                  // Şart satırı kısa tutulur ve en çok 1,3 kat büyür: Kolay Modun 8 satırı küçük ekranda da sığsın.
                  if (rule != null) ...[
                    const SizedBox(height: 8),
                    MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: GameRuleHint(text: rule, exceeded: vm.overThreshold)),
                  ],
                ],
              ),
            ),
          ),
          Expanded(child: WordGrid(vm: vm, reveal: reveal, notice: vm.notice == WordNotice.tooShort ? l.gameWordTooShort : null)),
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

/// Satırın yanında beliren uyarı (ör. eksik harf): ızgaranın üstünde süzülen hap. Kısa solma + kayma ile gelir, bir
/// sonraki tuşla kalkar.
class WordToast extends StatelessWidget {
  const WordToast({super.key, required this.text});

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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  color: p.errorSoft,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(color: p.error, width: 1.5),
                  boxShadow: p.cardShadow,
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

/// Ekrana sığan ızgara: kutu boyu hem genişliğe hem yüksekliğe göre hesaplanır (en çok 64 px), ortada durur.
/// Yazılan satırda sıradaki boş kutu imleçle belirir. Uyarı yazılan satırın hemen altında (yer yoksa üstünde) belirir;
/// boş satırları örter, harfleri değil.
class WordGrid extends StatelessWidget {
  const WordGrid({super.key, required this.vm, this.reveal, this.notice});

  final DailyWordViewModel vm;
  final WordRevealState? reveal;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final rows = vm.maxGuesses;
    final rv = reveal;
    return LayoutBuilder(
      builder: (context, c) {
        const pad = 12.0;
        final w = c.maxWidth - 48;
        final h = c.maxHeight - 2 * pad;
        final gap = (math.min(w, h) * .02).clamp(4.0, 8.0);
        final byW = (w - (WordRules.length - 1) * gap) / WordRules.length;
        final byH = (h - (rows - 1) * gap) / rows;
        final tile = math.max(0.0, math.min(64.0, math.min(byW, byH)));
        if (tile < 8) return Center(child: WordToast(text: notice));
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
                            ? WordRow(row: r + 1, tileSize: tile, gap: gap, letters: vm.current, active: true, cursor: rv == null)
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
              child: Center(child: WordToast(text: notice)),
            ),
          ],
        );
      },
    );
  }
}
