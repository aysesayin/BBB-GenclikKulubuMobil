import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/landmarks.dart';
import '../view_model/older_view_model.dart';
import 'landmark_card.dart';
import 'older_header.dart';
import 'older_prompt.dart';

/// Oyun alanı ve iki hareketi:
/// - gösterim ([_reveal]): gizli yıl kutusu döner, yıl sayarak açılır, sonra kartlar renklenir ve seri artar;
/// - kayma ([_move], yalnız doğru cevaptan sonra): alttaki kart üste kayar, üstteki sola çıkar, yenisi sağdan gelir.
/// Bu sürelerin toplamı view model'in gösterim süresine ([OlderViewModel.revealDelay]) göre seçildi.
class OlderPlaying extends StatefulWidget {
  const OlderPlaying({super.key, required this.vm, required this.reward, this.inTour = false});

  final OlderViewModel vm;
  final int reward;

  /// Oyun bugünün Günün Turu'nda: puan yolu yoksa şartın satırı ("Hedef: 5 seri") görünür.
  final bool inTour;

  @override
  State<OlderPlaying> createState() => _OlderPlayingState();
}

class _OlderPlayingState extends State<OlderPlaying> with TickerProviderStateMixin {
  static const _revealDuration = Duration(milliseconds: 760);
  static const _flipPart = Interval(0, .32, curve: Curves.easeInOut); // ~245 ms
  static const _countPart = Interval(.12, .9, curve: Curves.easeOutCubic); // ~590 ms
  static const _tonePart = Interval(.86, 1, curve: Curves.easeOut); // ~105 ms
  static const _moveDuration = Duration(milliseconds: 340);

  late final AnimationController _reveal = AnimationController(vsync: this, duration: _revealDuration)
    ..addStatusListener(_onReveal);
  late final AnimationController _move = AnimationController(vsync: this, duration: _moveDuration, value: 1);
  final _topSlot = GlobalKey();
  final _bottomSlot = GlobalKey();

  /// Ekrandaki çift ve gösterimi başlamış seçim (view model değişince farkı bulmak için).
  late Landmark _known;
  late Landmark _challenger;
  String? _pickedId;

  /// Kaymada üstten çıkan kart, renkleri ve alttan üste kayan kartın yol aldığı dikey uzaklık.
  Landmark? _leaving;
  OlderPhase _leavingTone = OlderPhase.asking;
  OlderPhase _keptTone = OlderPhase.asking;
  double _rise = 0;

  /// Gösterim bitene kadar çipler eski seriyi gösterir: sonuç yıl açılmadan belli olmasın.
  late int _bestShown;

  @override
  void initState() {
    super.initState();
    final vm = widget.vm;
    _known = vm.known;
    _challenger = vm.challenger;
    // Açılışta gösterim sürüyorsa son hâliyle (titreşim yok: seçim henüz bu ekranda değil).
    if (vm.revealing) _reveal.value = 1;
    _pickedId = vm.picked?.id;
    _bestShown = vm.best;
  }

  @override
  void didUpdateWidget(OlderPlaying old) {
    super.didUpdateWidget(old);
    final vm = widget.vm;
    final still = MediaQuery.disableAnimationsOf(context);
    if (vm.known.id != _known.id || vm.challenger.id != _challenger.id) {
      // Doğru cevaptan sonra alttaki kart üste geçti: eski konumundan kayar (gün değişince çift kaymadan gelir).
      if (vm.known.id == _challenger.id && !still) {
        _rise = _slotDistance();
        _leaving = _known;
        _leavingTone = landmarkToneOf(_known, _known, _challenger, _pickedId);
        _keptTone = landmarkToneOf(_challenger, _known, _challenger, _pickedId);
        _move.forward(from: 0);
      } else {
        _leaving = null;
        _move.value = 1;
      }
      _known = vm.known;
      _challenger = vm.challenger;
      _reveal.value = 0;
    }
    final picked = vm.picked?.id;
    if (picked != _pickedId) {
      _pickedId = picked;
      if (picked != null) {
        if (still) {
          _reveal.value = 1;
        } else {
          _reveal.forward(from: 0);
        }
      }
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    _move.dispose();
    super.dispose();
  }

  /// Sonuç renkle birlikte titreşir (dokunuşta hafif, yıl açılınca doğru / yanlış).
  void _onReveal(AnimationStatus status) {
    if (!status.isCompleted || _pickedId == null || !mounted) return;
    switch (widget.vm.phase) {
      case OlderPhase.correct:
        GameFeedback.correct();
      case OlderPhase.wrong:
        GameFeedback.wrong();
      case OlderPhase.asking:
        break;
    }
  }

  void _pick(Landmark x) {
    // Gösterim ya da kayma sürerken dokunuş yok sayılır (karo basılı görünümü bozulmasın diye düğme pasifleşmez).
    if (widget.vm.revealing || _move.isAnimating) return;
    GameFeedback.tap();
    unawaited(widget.vm.pick(x));
  }

  /// Önceki düzende alt yuvanın üst yuvaya uzaklığı (kayan kart buradan başlar).
  double _slotDistance() {
    final top = _topSlot.currentContext?.findRenderObject();
    final bottom = _bottomSlot.currentContext?.findRenderObject();
    if (top is! RenderBox || bottom is! RenderBox || !top.hasSize || !bottom.hasSize) return 0;
    return bottom.localToGlobal(Offset.zero).dy - top.localToGlobal(Offset.zero).dy;
  }

  /// Sayma başlangıcı: günün en eski yılının yüzyılı (ör. 1300). Her kart aynı yerden sayar, ipucu vermez.
  static int _countFrom(List<Landmark> xs) => xs.map((x) => x.year).reduce(math.min) ~/ 100 * 100;

  // Kaydırma, kenar boşluğu ve en büyük genişlik çerçeveden (GameScaffold).
  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: Listenable.merge([_reveal, _move]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final l = context.l10n;
    final vm = widget.vm;
    final r = _reveal.value;
    final moving = _move.isAnimating;
    final m = Curves.easeOutCubic.transform(_move.value);
    final toneT = _tonePart.transform(r);
    final holding = vm.phase == OlderPhase.correct && r < 1;
    if (!holding) _bestShown = vm.best;
    final streakShown = holding ? vm.streak - 1 : vm.streak;
    final from = _countFrom(vm.sequence);
    // Ekran okuyucuya seçim anında duyurulur (görsel gösterimi beklemez): doğruda yeni seri, yanlışta doğru cevap.
    final announcement = switch (vm.phase) {
      OlderPhase.correct => '${l.gameOlderCorrect} ${l.gameOlderStreak(vm.streak)}',
      OlderPhase.wrong => '${l.gameOlderWrong} ${l.gameOlderAnswer(vm.olderCard.name(l.localeName))}',
      OlderPhase.asking => null,
    };

    Widget card(Landmark x, {required bool hidden}) {
      final revealing = hidden && vm.revealing;
      var tone = landmarkToneOf(x, vm.known, vm.challenger, vm.picked?.id);
      var strength = toneT;
      // Kayan kart rengini yolda bırakır.
      if (moving && x.id == vm.known.id) {
        tone = _keptTone;
        strength = 1 - m;
      }
      final body = LandmarkCard(
        key: ValueKey(x.id),
        landmark: x,
        showYear: !hidden || vm.revealing,
        flip: hidden ? (revealing ? _flipPart.transform(r) : 0.0) : 1.0,
        year: revealing ? (from + (x.year - from) * _countPart.transform(r)).round() : x.year,
        tone: tone,
        toneStrength: strength,
        onTap: () => _pick(x),
      );
      // Yanlış seçilen kart yılı açılınca sallanır.
      final shake = vm.phase == OlderPhase.wrong && x.id == vm.picked?.id && r >= 1;
      return GameShake(key: ValueKey('shake-${x.id}'), trigger: shake, child: body);
    }

    final leaving = _leaving;
    final top = Stack(
      clipBehavior: Clip.none,
      children: [
        if (moving && leaving != null)
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: 1 - const Interval(0, .7).transform(_move.value),
                  child: FractionalTranslation(
                    translation: Offset(-.3 * m, 0),
                    child: LandmarkCard(landmark: leaving, showYear: true, tone: _leavingTone, interactive: false),
                  ),
                ),
              ),
            ),
          ),
        Transform.translate(offset: Offset(0, moving ? _rise * (1 - m) : 0), child: card(vm.known, hidden: false)),
      ],
    );
    final bottom = Opacity(
      opacity: moving ? m : 1.0,
      child: FractionalTranslation(translation: Offset(moving ? .5 * (1 - m) : 0.0, 0), child: card(vm.challenger, hidden: true)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OlderStatChips(streak: streakShown, best: _bestShown),
        // Oyunun kendi puanı varsa ödüle giden yol (hedef seri dahil); yoksa turdaysa yalnız şart satırı.
        if (widget.reward > 0) ...[
          const SizedBox(height: 12),
          OlderRewardTrack(streak: streakShown, goal: vm.goal, reward: widget.reward),
        ] else if (widget.inTour) ...[
          const SizedBox(height: 10),
          GameRuleHint(text: l.gameOlderGoal(vm.goal)),
        ],
        const SizedBox(height: 16),
        OlderPrompt(
          // Kayarken "Doğru!" yerini yeniden soruya bırakır.
          feedback: vm.phase != OlderPhase.asking ? vm.phase : (moving ? OlderPhase.correct : OlderPhase.asking),
          strength: vm.phase != OlderPhase.asking ? toneT : 1 - m,
          announcement: announcement,
        ),
        const SizedBox(height: 14),
        // Ekranda üstten alta: üst kart, VS, alt kart. Liste ters dizilir ki üst yuva en son çizilsin: alttan kayan
        // kart VS rozetinin ve yeni kartın üstünden geçer.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          verticalDirection: VerticalDirection.up,
          children: [
            KeyedSubtree(key: _bottomSlot, child: bottom),
            const OlderVersus(),
            KeyedSubtree(key: _topSlot, child: top),
          ],
        ),
      ],
    );
  }
}
