import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/di/locator.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../data/game_records.dart';
import '../../view_model/game_reward_mixin.dart';
import '../data/sprint_question.dart';

/// Ekranın evresi.
enum SprintPhase {
  /// Başlangıç kartı ("Başla").
  ready,

  /// 3-2-1 geri sayım (başlarken ve duraklatmadan dönerken).
  countdown,

  /// Süre akıyor.
  running,

  /// Duraklatıldı (uygulama arka planda ya da "?" açıldı): süre durur, "Devam et" görünür.
  paused,

  /// Süre doldu: sonuç.
  finished,
}

/// Hızlı Hesap: 60 saniyede olabildiğince çok işlem. Sınırsız, günlük değil; rekor (doğru sayısı) cihazda [GameRecords]
/// ile tutulur. Puan (günde bir): doğru sayısı [threshold]'a ulaştıysa ([goalMet]) sonuç gönderilir.
///
/// Zamanı ekran sürer ([advance], ekrandaki `Ticker`): view model'de zamanlayıcı yoktur, ekran kapanınca geride iş
/// kalmaz; testte süre elle ilerletilir. Yanlış cevap süreden [penalty] düşer, seriyi sıfırlar ve doğru cevap [revealLength]
/// boyunca gösterilir; doğru cevapta sıradaki soru hemen gelir. Zorluk doğru sayısıyla artar ([SprintLevel]).
class MathSprintViewModel extends BaseViewModel with GameRewardMixin {
  MathSprintViewModel({
    GameRecords? records,
    GamesRepository? repository,
    int? threshold,
    math.Random? random,
    this.runLength = defaultRunLength,
  }) : _records = records ?? sl<GameRecords>(),
      rewardRepository = repository ?? gamesRepositoryOrNull(),
      threshold = GameThreshold.defaults[GameIds.mathSprint]!.clamp(threshold),
      _gen = SprintQuestionGenerator(random);

  static const defaultRunLength = Duration(seconds: 60);
  static const countdownLength = Duration(seconds: 3);
  static const penalty = Duration(seconds: 3);
  static const revealLength = Duration(milliseconds: 700);
  static const penaltyFlashLength = Duration(milliseconds: 900);

  /// Bu süre kalınca uyarı rengi ve "Son saniyeler!".
  static const hurryAt = Duration(seconds: 10);

  final Duration runLength;

  @override
  final GamesRepository? rewardRepository;

  @override
  String get rewardGameId => GameIds.mathSprint;

  /// Puan hedefi: en az kaç doğru (panelden).
  final int threshold;
  final GameRecords _records;
  final SprintQuestionGenerator _gen;

  SprintPhase _phase = SprintPhase.ready;
  SprintPhase? _pausedFrom;
  Duration _remaining = Duration.zero;
  Duration _countdownLeft = Duration.zero;
  Duration _revealLeft = Duration.zero;
  Duration _penaltyLeft = Duration.zero;
  SprintQuestion? _question;
  int? _picked;
  int _correct = 0, _wrong = 0, _streak = 0, _bestStreak = 0;
  int? _previousBest;
  bool _newRecord = false;

  /// Kalan sürenin oranı (1 → 0): süre çubuğu her karede bunu dinler, ekranın geri kalanı yalnız saniye değişince çizilir.
  final ValueNotifier<double> progress = ValueNotifier(1);

  SprintPhase get phase => _phase;

  /// Süre akıyor ya da geri sayım sürüyor (ekranın Ticker'ı çalışır).
  bool get ticking => _phase == SprintPhase.countdown || _phase == SprintPhase.running;

  /// Oyun ekranı (geri sayım, koşu, duraklatma): üstte sayaçlar, ortada soru, altta seçenekler.
  bool get inRun => _phase == SprintPhase.countdown || _phase == SprintPhase.running || _phase == SprintPhase.paused;

  Duration get remaining => _remaining;
  int get secondsLeft => (_remaining.inMilliseconds / 1000).ceil();

  /// Son saniyeler: süre [hurryAt] ya da altında.
  bool get hurry => inRun && _question != null && _remaining <= hurryAt;

  /// Geri sayımda ekrandaki sayı (3, 2, 1).
  int get countdown => math.max(1, (_countdownLeft.inMilliseconds / 1000).ceil());

  /// Ekrandaki soru (ilk geri sayımda null).
  SprintQuestion? get question => _question;
  SprintLevel get level => SprintLevel.forCorrect(_correct);

  /// Yanlış cevaptan sonra doğru cevap gösteriliyor: seçenekler dokunulmaz.
  bool get revealing => _picked != null;

  /// Yanlış seçilen seçenek (gösterim sırasında).
  int? get picked => _picked;

  /// "−3 sn" kısa gösterimi.
  bool get penaltyVisible => _penaltyLeft > Duration.zero;

  int get correct => _correct;
  int get wrong => _wrong;
  int get streak => _streak;
  int get bestStreak => _bestStreak;
  int get answered => _correct + _wrong;
  int get accuracyPercent => answered == 0 ? 0 : (_correct * 100 / answered).round();

  /// Kayıtlı rekor (0 ya da hiç oynanmamışsa null).
  int? get record => switch (_records.of(GameIds.mathSprint)?.best) {
    final int b when b > 0 => b,
    _ => null,
  };

  /// Bu oyundan önceki rekor (sonuç ekranı için; yoksa null).
  int? get previousBest => _previousBest;

  /// Bu oyunla birlikte en iyi sonuç.
  int get best => math.max(_previousBest ?? 0, _correct);
  bool get newRecord => _newRecord;

  /// Doğru sayısı puan hedefine ulaştı.
  bool get goalMet => _correct >= threshold;

  /// Başla / Tekrar oyna: sayaçlar sıfırlanır, 3-2-1 başlar.
  void start() {
    if (inRun) return;
    _previousBest = record;
    _remaining = runLength;
    _question = null;
    _picked = null;
    _revealLeft = Duration.zero;
    _penaltyLeft = Duration.zero;
    _correct = _wrong = _streak = _bestStreak = 0;
    _newRecord = false;
    clearReward();
    _beginCountdown();
  }

  void _beginCountdown() {
    _phase = SprintPhase.countdown;
    _countdownLeft = countdownLength;
    _syncProgress();
    notify();
  }

  /// Süreyi [dt] kadar ilerletir (ekranın Ticker'ı her karede çağırır). Görünen bir şey değişince bildirir.
  void advance(Duration dt) {
    if (dt <= Duration.zero || !ticking) return;
    switch (_phase) {
      case SprintPhase.countdown:
        final shown = countdown;
        _countdownLeft -= dt;
        if (_countdownLeft <= Duration.zero) {
          _phase = SprintPhase.running;
          _question ??= _gen.next(level);
          notify();
        } else if (countdown != shown) {
          notify();
        }
      case SprintPhase.running:
        final second = secondsLeft;
        var changed = false;
        _remaining -= dt;
        if (_revealLeft > Duration.zero) {
          _revealLeft -= dt;
          if (_revealLeft <= Duration.zero) {
            _picked = null;
            _question = _gen.next(level, previous: _question);
            changed = true;
          }
        }
        if (_penaltyLeft > Duration.zero) {
          _penaltyLeft -= dt;
          if (_penaltyLeft <= Duration.zero) changed = true;
        }
        if (_remaining <= Duration.zero) {
          _finish();
          return;
        }
        _syncProgress();
        if (changed || secondsLeft != second) notify();
      case _:
        break;
    }
  }

  /// Kişi [value] seçeneğine dokundu: doğruysa true, yanlışsa false; koşu dışında ya da doğru cevap gösterilirken null.
  bool? answer(int value) {
    final q = _question;
    if (_phase != SprintPhase.running || q == null || revealing) return null;
    if (value == q.answer) {
      _correct++;
      _streak++;
      _bestStreak = math.max(_bestStreak, _streak);
      _question = _gen.next(level, previous: q);
      notify();
      return true;
    }
    _wrong++;
    _streak = 0;
    _remaining -= penalty;
    _penaltyLeft = penaltyFlashLength;
    if (_remaining <= Duration.zero) {
      _finish();
      return false;
    }
    _picked = value;
    _revealLeft = revealLength;
    _syncProgress();
    notify();
    return false;
  }

  /// Uygulama arka plana geçti ya da "Nasıl oynanır?" açıldı: süre durur.
  void pause() {
    if (!ticking) return;
    _pausedFrom = _phase;
    _phase = SprintPhase.paused;
    notify();
  }

  /// "Devam et": kısa 3-2-1'den sonra aynı sorudan sürer.
  void resume() {
    if (_phase != SprintPhase.paused) return;
    _pausedFrom = null;
    _beginCountdown();
  }

  /// Duraklatmadan önceki evre (testler ve ekran okuyucu metni için).
  SprintPhase? get pausedFrom => _pausedFrom;

  void _finish() {
    _remaining = Duration.zero;
    _picked = null;
    _revealLeft = Duration.zero;
    _phase = SprintPhase.finished;
    _newRecord = _correct > 0 && (_previousBest == null || _correct > _previousBest!);
    _syncProgress();
    notify();
    // Yerel kayıt: bellekte hemen yazılır (yeni oyunun başlangıç kartı yeni rekoru görür), diske yazım beklenmez.
    unawaited(_records.submit(GameIds.mathSprint, _correct).then<void>((_) {}, onError: (Object _) {}));
    if (!goalMet) return;
    unawaited(
      sendReward(
        GameFinish(
          sessionId: 'sprint-${DateTime.now().microsecondsSinceEpoch}',
          durationMs: runLength.inMilliseconds,
          moves: answered,
          score: _correct,
          summary: 'Hızlı Hesap · $_correct doğru',
        ),
      ),
    );
  }

  void _syncProgress() {
    final total = runLength.inMicroseconds;
    progress.value = total == 0 ? 0 : (_remaining.inMicroseconds / total).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }
}
