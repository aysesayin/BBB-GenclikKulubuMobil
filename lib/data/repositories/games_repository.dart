import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_result.dart';
import '../../core/utils/day_key.dart' show dayKeyOf;
import '../models/games/game.dart';
import '../models/games/game_settings.dart';
import '../models/games/quiz_tour.dart';
import '../models/games/tour_reward.dart';
import '../services/games_service.dart';
import 'daily_tour_store.dart';

abstract interface class GamesRepository {
  Future<ApiResult<List<Game>>> games();

  /// Aktif turnuva yoksa `Success(null)`.
  Future<ApiResult<Tournament?>> tournament();

  /// Oyun bitti: puan sunucuda. Misafirde istek atılmaz (`signInRequired`); başarısız oyunda puan istenmez.
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result);

  /// Günün Turu puan kuralları (panelde `oyun-gunun-turu`, `oyun-haftalik-tur`); kural yoksa [TourRewardRules.none].
  Future<ApiResult<TourRewardRules>> tourRules();

  /// Panelin oyun ayarları: aç/kapat ve "doğru" eşiği. Uç yoksa [GameSettings.none]; hata [Failure] (varsa son ayar
  /// `cached`'te).
  Future<ApiResult<GameSettings>> gameSettings();

  /// Hak edilen ve henüz istenmeyen tur puanını ister: bugünün turu hatasız bittiyse günlük, haftanın 7 günü de
  /// hatasızsa haftalık bonus. Sonuç [DailyTourController.saveClaim] ile güne yazılır (controller dinleyenlere bildirir).
  /// Oyun bitişi ve Oyunlar sayfası beklemeden çağırır; hata fırlatmaz. Süren istek varken gelen çağrı onu bekler.
  Future<void> claimTourIfDue();

  /// "Nerede Bu?" turları (canlıda koordinatlı, görselli tesisler).
  Future<ApiResult<List<WhereRound>>> whereRounds();

  /// Bursa Yapbozu fotoğrafları, günün sırasıyla (ilk yüklenen kullanılır). Boş → uygulamadaki çizim.
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos();

  /// Puansız Bilgi Yarışması turu (canlı): sunucunun seçtiği [count] soru ([language] `tr`/`en`), doğru şıksız.
  Future<ApiResult<QuizTour>> startQuizTour({required int count, required String language});

  /// Turdaki sorunun seçilen şıkkını denetler → doğru mu, doğru şık, açıklama.
  Future<ApiResult<QuizCheck>> checkQuizAnswer({required String tourId, required String questionId, required String optionId});
}

class GamesRepositoryImpl implements GamesRepository {
  GamesRepositoryImpl(this._s, {bool Function()? isGuest, DailyTourController? tour}) : _isGuest = isGuest ?? (() => false), _tour = tour;
  final GamesService _s;
  final bool Function() _isGuest;
  final DailyTourController? _tour;

  /// Kurallar bu oturumda alındı (kural yoksa da): [claimTourIfDue] boş kural için yeniden istemez.
  bool _rulesLoaded = false;

  /// Süren tur puanı isteği; ikinci çağrı yeni istek açmaz, bunu bekler.
  Future<void>? _claiming;

  @override
  Future<ApiResult<List<Game>>> games() => _s.games();
  @override
  Future<ApiResult<Tournament?>> tournament() => _s.tournament();
  @override
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result) async {
    // Oyunu bitirmek (kazansın kaybetsin, misafirde de) Günün Turu'nda adımı bitirir. Tur yazılamasa da sonuç gönderilir.
    try {
      await _tour?.markFinished(gameId, result);
    } on Object {
      // Tur isteğe bağlı: cihaz kaydı başarısızsa oyunun gönderimi takılmasın.
    }
    // Üçüncü doğru adım turun puanını açar: arka planda istenir, oyunun kendi sonucu beklemez.
    unawaited(claimTourIfDue());
    if (!result.success) return const Success(GameScoreResult());
    if (_isGuest()) return const Success(GameScoreResult(signInRequired: true));
    return _s.finish(gameId, result);
  }

  @override
  Future<ApiResult<GameSettings>> gameSettings() => _s.gameSettings();

  @override
  Future<ApiResult<TourRewardRules>> tourRules() async {
    final r = await _s.tourRules();
    if (r is Success<TourRewardRules>) _rulesLoaded = true;
    return r;
  }

  @override
  Future<void> claimTourIfDue() => _claiming ??= _claimTour().whenComplete(() => _claiming = null);

  Future<void> _claimTour() async {
    try {
      final tour = _tour;
      final today = tour?.today;
      if (tour == null || today == null || !today.perfect) return;
      // Misafirken alınan "giriş yap" sonucu yalnız bellekte: giriş yapıldıysa düşer, puan şimdi istenir.
      if (!_isGuest()) tour.clearSignInRequired();
      // Oyunlar sayfası açılmadan (derin bağlantıyla) biten turda kurallar henüz yok: bir kez istenir.
      if (!_rulesLoaded && tour.rules == TourRewardRules.none) {
        if (await tourRules() case Success(:final data)) tour.rules = data;
      }
      if (tour.dailyClaimDue) {
        await _claim(tour, TourRewardKind.daily, key: 'tour-${today.day}', summary: 'Günün Turu · ${today.correctCount}/${today.steps.length}');
      }
      if (tour.weeklyClaimDue) {
        final week = tour.week;
        await _claim(
          tour,
          TourRewardKind.weekly,
          key: 'tour-week-${dayKeyOf(week.days.first.date)}',
          summary: 'Haftalık Tur · ${week.perfectCount}/${TourWeek.bonusDays}',
        );
      }
    } on Object catch (e) {
      // Cihaz kaydı yazılamadı vb.: puan sonraki tetikte (oyun bitişi, Oyunlar sayfası) yeniden istenir.
      debugPrint('[games] tur puanı: $e');
    }
  }

  /// Misafirde istek yok ("giriş yap", yalnız bellekte). Sunucunun cevabı (puan, hak doldu, onayda, puansız) güne
  /// yazılır; ağ/sunucu hatası yazılmaz, sonra yeniden istenir. [key] dönemin `Idempotency-Key`'i: yeniden deneme çift
  /// puan vermez.
  Future<void> _claim(DailyTourController tour, TourRewardKind kind, {required String key, required String summary}) async {
    if (_isGuest()) return tour.saveClaim(kind, const GameScoreResult(signInRequired: true));
    if (await _s.claimTour(kind, key: key, summary: summary) case Success(:final data)) await tour.saveClaim(kind, data);
  }

  @override
  Future<ApiResult<List<WhereRound>>> whereRounds() => _s.whereRounds();

  @override
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos() => _s.puzzlePhotos();

  @override
  Future<ApiResult<QuizTour>> startQuizTour({required int count, required String language}) =>
      _s.startQuizTour(count: count, language: language);

  @override
  Future<ApiResult<QuizCheck>> checkQuizAnswer({required String tourId, required String questionId, required String optionId}) =>
      _s.checkQuizAnswer(tourId: tourId, questionId: questionId, optionId: optionId);
}
