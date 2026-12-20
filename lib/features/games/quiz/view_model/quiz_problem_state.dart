import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/games/game.dart';
import 'bursa_quiz_round.dart';

/// Canlı turun son hatası ve hız sınırı geri sayımı (`rate_limit.asildi` → `Retry-After` saniye; gelmezse 5 sn).
/// Geri sayım sürerken her saniye dinleyenlere bildirir; süre dolunca durur.
mixin QuizProblemState on BaseViewModel {
  /// Şimdiki an (testte sahte saat).
  DateTime now();

  /// Saniyelik sayaç üreticisi (testte sahte zamanlayıcı).
  Timer periodicTimer(Duration period, void Function(Timer timer) onTick);

  QuizProblem? _problem;
  DateTime? _retryAt;
  Timer? _retryTimer;

  /// Son hata (başlatma ya da denetim); yoksa null.
  QuizProblem? get problem => _problem;

  /// Hız sınırında yeniden denemeye kalan saniye (0 = şimdi denenebilir).
  int get retryInSeconds {
    final at = _retryAt;
    if (at == null) return 0;
    return math.max(0, (at.difference(now()).inMilliseconds / 1000).ceil());
  }

  @protected
  void setProblem(QuizProblem p, AppException error) {
    clearProblem();
    _problem = p;
    if (p != QuizProblem.rateLimited) return;
    final seconds = switch (error) {
      RateLimitException(:final retryAfterSeconds?) when retryAfterSeconds > 0 => retryAfterSeconds,
      _ => 5,
    };
    _retryAt = now().add(Duration(seconds: seconds));
    _retryTimer = periodicTimer(const Duration(seconds: 1), (timer) {
      if (isDisposed || retryInSeconds == 0) timer.cancel();
      if (!isDisposed) notify();
    });
  }

  @protected
  void clearProblem() {
    _problem = null;
    _retryAt = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }
}

/// Oyun sonucunun bir kez bildirilmesi (`GamesRepository.finish`); hata olursa aynı oturumla yeniden denenir.
mixin QuizResultState on BaseViewModel {
  bool _submitting = false;
  GameScoreResult? _result;
  bool _submitFailed = false;

  bool get submitting => _submitting;
  GameScoreResult? get result => _result;
  bool get submitFailed => _submitFailed;

  @protected
  void resetResult() {
    _submitting = false;
    _result = null;
    _submitFailed = false;
  }

  @protected
  Future<void> submitResult(Future<ApiResult<GameScoreResult>> Function() send) async {
    _submitting = true;
    _submitFailed = false;
    notify();
    final r = await send();
    if (isDisposed) return;
    _submitting = false;
    switch (r) {
      case Success(:final data):
        _result = data;
      case Failure():
        _submitFailed = true;
    }
    notify();
  }
}

/// Soru sayacı: saniyede bir azalır, sıfırda [onTimeUp]. [countdownPaused] iken (cevaplandı, şık denetimde) saymaz.
mixin QuizCountdownState on BaseViewModel {
  int _secondsLeft = 0;
  Timer? _countdown;

  /// Kalan saniye (sayaç kurulmadıysa son değer).
  int get countdownSeconds => _secondsLeft;

  bool get countdownPaused;

  @protected
  void onTimeUp();

  @protected
  void startCountdown(int seconds, Timer Function(Duration period, void Function(Timer timer) onTick) periodic) {
    stopCountdown();
    _secondsLeft = seconds;
    _countdown = periodic(const Duration(seconds: 1), (_) {
      if (isDisposed || countdownPaused) return;
      _secondsLeft = math.max(0, _secondsLeft - 1);
      if (_secondsLeft == 0) {
        stopCountdown();
        onTimeUp();
      }
      notify();
    });
  }

  @protected
  void stopCountdown() {
    _countdown?.cancel();
    _countdown = null;
  }

  @override
  void dispose() {
    stopCountdown();
    super.dispose();
  }
}
