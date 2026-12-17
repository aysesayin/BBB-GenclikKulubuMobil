import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/utils/day_key.dart' show dayKeyOf;
import '../../../data/models/games/game.dart';
import '../../../data/repositories/games_repository.dart';

/// Günlük bulmacaların ortak işleyişi (Bursa Yapbozu, Dörtlü Bul, Hangisi Daha Eski?): herkese aynı gün aynı bulmaca;
/// ilerleme cihazda oturuma (`user.`) ve güne özgü anahtarla saklanır, biten gün yeniden oynanmaz. Sonuç bir kez
/// gönderilir (oturum kimliği güne bağlı), yanıt da günün kaydına yazılır ki tekrar gönderilmesin. Gönderim yarıda
/// kaldıysa (uygulama kapandı) gün yeniden açılınca aynı kimlikle yeniden gönderilir. Puan sunucuda: panelde kodu
/// `oyun-<ad>` olan Oyun görevi yoksa oyun puansızdır.
abstract class DailyGameViewModel extends BaseViewModel {
  DailyGameViewModel(this.repo, this.store, {required this.gameId, required this.storagePrefix, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  @protected
  final GamesRepository repo;
  @protected
  final CacheStore store;
  final String gameId;

  /// `user.` önekli: çıkışta ve hesap değişiminde silinir, başka kullanıcıya geçmez.
  final String storagePrefix;
  final DateTime Function() _clock;

  String _day = '';
  GameScoreResult? _result;
  bool _submitting = false;
  bool _submitFailed = false;
  bool _finishedNow = false;

  /// Günün anahtarı (`yyyy-MM-dd`); başlık ve paylaşım etiketi `dayLabelOf` ile.
  String get day => _day;
  DateTime get now => _clock();
  GameScoreResult? get result => _result;
  bool get submitting => _submitting;
  bool get submitFailed => _submitFailed;

  /// Bu oturumda bitti (kutlama yalnız o an oynar; ertesi açılışta tekrar etmez).
  bool get finishedNow => _finishedNow;

  /// Günün bulmacası bitti (kazanıldı ya da kaybedildi).
  bool get finished;

  /// Kayıtlı günün ertesi gece yarısı: yeni bulmacanın geldiği an.
  DateTime get nextPuzzleAt {
    final d = DateTime.parse(_day);
    return DateTime(d.year, d.month, d.day + 1);
  }

  String get _key => '$storagePrefix$_day';

  /// Günün durumunu sıfırla (bulmaca [day]'e göre kurulur).
  @protected
  void resetDay();

  /// Günün kaydını oku (yalnız bu oyunun alanları; sonuç [DailyGameViewModel]'de).
  @protected
  void restore(Map<String, dynamic> json);

  /// Günün kaydı (yalnız bu oyunun alanları).
  @protected
  Map<String, dynamic> toJson();

  /// Bitmiş oyunun özeti.
  @protected
  GameFinish summary();

  /// Bugünü kur: durum sıfırlanır, kayıt okunur, dünün kaydı silinir; bitmiş ama gönderilmemiş gün yeniden gönderilir.
  @protected
  void startDay() {
    final today = _clock();
    _day = dayKeyOf(today);
    _result = null;
    _submitting = false;
    _submitFailed = false;
    _finishedNow = false;
    resetDay();
    final j = store.readJson(_key);
    if (j != null) {
      restore(j);
      if (j['result'] case final Map<dynamic, dynamic> res) {
        try {
          _result = GameScoreResult.fromJson(res.cast<String, dynamic>());
        } on Object {
          _result = null;
        }
        // "Giriş gerekli" kesin sonuç değil: girişten sonra yeniden gönderilsin.
        if (_result?.signInRequired ?? false) _result = null;
      }
    }
    unawaited(store.remove('$storagePrefix${dayKeyOf(DateTime(today.year, today.month, today.day - 1))}'));
    if (finished && _result == null) unawaited(submit());
  }

  /// Gün değiştiyse (ekran gece yarısı açık kaldı, uygulamaya dönüldü) yeni bulmacaya geçer.
  void checkDay() {
    if (dayKeyOf(_clock()) == _day) return;
    startDay();
    notify();
  }

  @protected
  Future<void> save() => store.writeJson(_key, {
    ...toJson(),
    if (_result case final r? when !r.signInRequired) 'result': r.toJson(),
  });

  /// Oyun şimdi bitti: kaydet, kutlamayı aç, sonucu gönder. Kayıt sırasında gece yarısı geçip [checkDay] yeni güne
  /// geçtiyse gönderilmez: yeni günün boş bulmacası sonuç diye gitmesin (dünün kaydı zaten yazıldı).
  @protected
  Future<void> complete() async {
    _finishedNow = true;
    final day = _day;
    await save();
    if (day != _day) return;
    notify();
    await submit();
  }

  @protected
  Future<void> submit() async {
    if (_submitting) return;
    _submitting = true;
    _submitFailed = false;
    notify();
    // Yanıt gelmeden gece yarısı geçip [checkDay] yeni güne geçtiyse dünün sonucu bugünün kaydına yazılmaz.
    final day = _day;
    final r = await repo.finish(gameId, summary());
    if (isDisposed || day != _day) return;
    _submitting = false;
    switch (r) {
      case Success(:final data):
        _result = data;
        await save();
      case Failure():
        _submitFailed = true;
    }
    notify();
  }

  Future<void> retrySubmit() async {
    if (finished && (_result == null || _result!.signInRequired) && !_submitting) await submit();
  }
}
