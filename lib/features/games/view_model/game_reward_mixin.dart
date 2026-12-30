import 'package:flutter/foundation.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/games/game.dart';
import '../../../data/models/games/game_settings.dart';
import '../../../data/repositories/games_repository.dart';

/// Panelin puan hedefi (`GameSettingsController`); kayıtlı değilse (DI'sız test) null → varsayılan.
int? panelThresholdOf(String gameId) =>
    sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(gameId) : null;

/// Oyun deposu; kayıtlı değilse (DI'sız test) null → oyun puansız.
GamesRepository? gamesRepositoryOrNull() => sl.isRegistered<GamesRepository>() ? sl<GamesRepository>() : null;

/// Sınırsız oyunların puanı (Hızlı Parmak, Hızlı Hesap, 2048, Satranç): hedefe ulaşan oyunun sonucu bir kez gönderilir
/// ([sendReward]), yanıt ekranda puan satırı olur. Günde bir kez puan verilmesi sunucuda; oyun yine sınırsız oynanır.
/// Yeni oyun başlayınca [clearReward]: önceki oyunun geç gelen yanıtı yeni oyunun ekranına düşmez.
mixin GameRewardMixin on BaseViewModel {
  @protected
  GamesRepository? get rewardRepository;

  @protected
  String get rewardGameId;

  GameFinish? _sent;
  GameScoreResult? _result;
  bool _submitting = false;
  bool _submitFailed = false;

  GameScoreResult? get result => _result;
  bool get submitting => _submitting;
  bool get submitFailed => _submitFailed;

  @protected
  void clearReward() {
    _sent = null;
    _result = null;
    _submitting = false;
    _submitFailed = false;
  }

  @protected
  Future<void> sendReward(GameFinish finish) async {
    final repo = rewardRepository;
    if (repo == null) return;
    clearReward();
    _sent = finish;
    _submitting = true;
    notify();
    final r = await repo.finish(rewardGameId, finish);
    if (isDisposed || !identical(_sent, finish)) return;
    _submitting = false;
    switch (r) {
      case Success(:final data):
        _result = data;
      case Failure():
        _submitFailed = true;
    }
    notify();
  }

  /// "Tekrar dene": aynı oyun aynı oturum kimliğiyle yeniden gönderilir (çift puan olmaz).
  Future<void> retrySubmit() async {
    if (_sent case final f? when _submitFailed && !_submitting) await sendReward(f);
  }
}
