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

/// Hızlı Parmak'ın aşaması: başlangıç kartı → 3-2-1 → oyun → sonuç.
enum SpeedTapPhase { ready, countdown, playing, finished }

/// Bir dokunuşun sonucu (ekran titreşimi ve duyuruyu buna göre verir).
enum SpeedTapOutcome {
  /// Sıradaki sayı: karo "bitti" olur.
  correct,

  /// Sıradaki değil: hata sayılır, süreye [SpeedTapViewModel.penalty] eklenir.
  wrong,

  /// 25'e dokunuldu: süre durdu, sonuç yazılıyor.
  finished,

  /// Oyun sürmüyor ya da karo zaten bitti: hiçbir şey olmaz.
  ignored,
}

/// Hızlı Parmak: 5×5 ızgarada karışık dizilmiş 1–25'e sırayla dokunulur. Sınırsız, günlük değil; en iyi süre
/// cihazda [GameRecords] ile tutulur (milisaniye, küçük olan iyi). Süre geri sayım bitince başlar; yanlış her dokunuş
/// süreye 1 sn ekler. Uygulama arka plana geçerse koşu iptal edilir ([cancelRun]): süre yanlış ölçülmesin.
///
/// Puan (günde bir): süre [threshold] saniyeyi geçmediyse ([goalMet]) sonuç gönderilir.
class SpeedTapViewModel extends BaseViewModel with GameRewardMixin {
  SpeedTapViewModel({
    GameRecords? records,
    GamesRepository? repository,
    int? threshold,
    Duration Function()? clock,
    math.Random Function()? random,
    this.countdownStep = const Duration(milliseconds: 800),
    this.penaltyFlash = const Duration(milliseconds: 700),
  }) : _records = records ?? sl<GameRecords>(),
       rewardRepository = repository ?? gamesRepositoryOrNull(),
       threshold = GameThreshold.defaults[GameIds.speedTap]!.clamp(threshold),
       _clock = clock ?? _stopwatchClock(),
       _random = random ?? math.Random.new;

  /// Izgaradaki sayı adedi ve sütun sayısı.
  static const count = 25;
  static const columns = 5;

  /// Geri sayımın başladığı sayı.
  static const countdownFrom = 3;

  /// Yanlış dokunuşun cezası.
  static const penalty = Duration(seconds: 1);

  /// Geri sayımın her adımı (3 → 2 → 1 → oyun).
  final Duration countdownStep;

  /// Yanlış karonun kırmızı ve "+1 sn"nin ekranda kaldığı süre.
  final Duration penaltyFlash;

  final GameRecords _records;

  @override
  final GamesRepository? rewardRepository;

  @override
  String get rewardGameId => GameIds.speedTap;

  /// Puan hedefi: en çok kaç saniye (panelden).
  final int threshold;

  /// Tekdüze (duvar saatinden bağımsız) geçen süre; testte sahte saat.
  final Duration Function() _clock;

  /// Her turda yeni karıştırıcı (testte sabit tohum).
  final math.Random Function() _random;

  static Duration Function() _stopwatchClock() {
    final sw = Stopwatch()..start();
    return () => sw.elapsed;
  }

  SpeedTapPhase _phase = SpeedTapPhase.ready;
  List<int> _board = List.generate(count, (i) => i + 1);
  int _countdown = 0;
  int _next = 1;
  int _mistakes = 0;
  int? _flashWrong;
  int _run = 0;
  Duration? _startedAt;
  Duration? _final;
  bool _newRecord = false;
  int? _previousBest;
  bool _interrupted = false;
  Timer? _countdownTimer;
  Timer? _flashTimer;

  SpeedTapPhase get phase => _phase;

  /// Karoların sırası (soldan sağa, yukarıdan aşağı); her turda yeniden karışır.
  List<int> get board => _board;

  /// Geri sayımda ekrandaki sayı (3, 2, 1).
  int get countdown => _countdown;

  /// Dokunulması gereken sayı (1–25; bitince 26).
  int get next => _next;

  /// Tamamlanan sayı adedi.
  int get done => _next - 1;

  int get mistakes => _mistakes;

  /// Az önce yanlış dokunulan sayı ([penaltyFlash] boyunca); yoksa null.
  int? get flashWrong => _flashWrong;

  /// Kaçıncı koşu (her [start]'ta artar): ekran bitiş anını (kutlama, duyuru) bir kez işler.
  int get run => _run;

  /// Bu koşu rekor kırdı (ilk bitirilen oyun da rekordur).
  bool get newRecord => _newRecord;

  /// Bu koşudan önceki en iyi süre (ms); ilk oyunda null.
  int? get previousBest => _previousBest;

  /// Son koşu, uygulama arka plana geçtiği için iptal edildi.
  bool get interrupted => _interrupted;

  /// Cihazdaki kayıt: en iyi süre (ms) ve oynama sayısı.
  GameRecord? get record => _records.of(GameIds.speedTap);

  bool isDone(int number) => number < _next;

  /// Biten koşu puan hedefini tutturdu (cezalar dahil).
  bool get goalMet => switch (_final) {
    final f? => f <= Duration(seconds: threshold),
    _ => false,
  };

  /// Ekrandaki süre: oyunda geçen süre + cezalar; bitince son süre; öncesinde 0.
  Duration get elapsed {
    final fin = _final;
    if (fin != null) return fin;
    final start = _startedAt;
    if (_phase != SpeedTapPhase.playing || start == null) return Duration.zero;
    return _clock() - start + penalty * _mistakes;
  }

  /// Yeni tur: sayılar karışır, 3-2-1 başlar. Sonuç ekranındaki "Tekrar oyna" ve oyundaki "Baştan başla" da bunu çağırır.
  void start() {
    _cancelTimers();
    _board = List.generate(count, (i) => i + 1)..shuffle(_random());
    _next = 1;
    _mistakes = 0;
    _flashWrong = null;
    _startedAt = null;
    _final = null;
    _newRecord = false;
    _previousBest = null;
    _interrupted = false;
    clearReward();
    _run++;
    _phase = SpeedTapPhase.countdown;
    _countdown = countdownFrom;
    notify();
    _scheduleCountdown();
  }

  void _scheduleCountdown() {
    _countdownTimer = Timer(countdownStep, () {
      if (isDisposed || _phase != SpeedTapPhase.countdown) return;
      if (_countdown > 1) {
        _countdown--;
        notify();
        _scheduleCountdown();
      } else {
        _countdown = 0;
        _phase = SpeedTapPhase.playing;
        _startedAt = _clock();
        notify();
      }
    });
  }

  /// Karoya dokunuş.
  SpeedTapOutcome tap(int number) {
    if (_phase != SpeedTapPhase.playing || _final != null || number < _next) return SpeedTapOutcome.ignored;
    if (number != _next) {
      _mistakes++;
      _flashWrong = number;
      _flashTimer?.cancel();
      _flashTimer = Timer(penaltyFlash, () {
        _flashWrong = null;
        notify();
      });
      notify();
      return SpeedTapOutcome.wrong;
    }
    _next++;
    if (_next <= count) {
      notify();
      return SpeedTapOutcome.correct;
    }
    // Süre son dokunuş anında durur; kayıt yazılınca sonuç ekranı gelir.
    _final = elapsed;
    _flashTimer?.cancel();
    _flashWrong = null;
    notify();
    unawaited(_finish());
    return SpeedTapOutcome.finished;
  }

  Future<void> _finish() async {
    final run = _run;
    final ms = _final!.inMilliseconds;
    final previous = record?.best;
    var better = false;
    try {
      better = await _records.submit(GameIds.speedTap, ms, lowerIsBetter: true);
    } on Object {
      // Depo yazılamadı: sonuç yine gösterilir, rekor sayılmaz.
    }
    // Bu arada yeni tur başladıysa (Baştan başla) eski turun sonucu ekrana gelmez.
    if (isDisposed || run != _run) return;
    _previousBest = previous;
    _newRecord = better;
    _phase = SpeedTapPhase.finished;
    notify();
    if (!goalMet) return;
    await sendReward(
      GameFinish(
        sessionId: 'tap-${DateTime.now().microsecondsSinceEpoch}',
        durationMs: ms,
        score: ms,
        summary: 'Hızlı Parmak · ${(ms / 1000).toStringAsFixed(2)} sn',
      ),
    );
  }

  /// Uygulama arka plana geçti: süren geri sayım ya da oyun iptal, başlangıç kartına dönülür. Bitmiş (ya da kaydı
  /// yazılmakta olan) tur ve başlangıç kartı etkilenmez.
  void cancelRun() {
    final running = _phase == SpeedTapPhase.countdown || (_phase == SpeedTapPhase.playing && _final == null);
    if (!running) return;
    _cancelTimers();
    _phase = SpeedTapPhase.ready;
    _countdown = 0;
    _next = 1;
    _mistakes = 0;
    _flashWrong = null;
    _startedAt = null;
    _interrupted = true;
    notify();
  }

  void _cancelTimers() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _flashTimer?.cancel();
    _flashTimer = null;
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  @visibleForTesting
  bool get hasTimers => (_countdownTimer?.isActive ?? false) || (_flashTimer?.isActive ?? false);
}
