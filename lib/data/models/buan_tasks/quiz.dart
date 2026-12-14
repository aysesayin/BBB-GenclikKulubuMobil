import 'package:freezed_annotation/freezed_annotation.dart';

import '../buan/buan_task.dart';

part 'quiz.freezed.dart';
part 'quiz.g.dart';

@freezed
abstract class QuizOption with _$QuizOption {
  const factory QuizOption({required String id, required String label}) = _QuizOption;

  factory QuizOption.fromJson(Map<String, dynamic> json) => _$QuizOptionFromJson(json);
}

/// Soru. Doğru cevap istemciye GÖNDERİLMEZ (anti-cheat). Canlıda [id] oturuma özgü opak kimliktir; şık kimliği
/// oturumdaki sıradır (`"0"`–`"3"`).
@freezed
abstract class QuizQuestion with _$QuizQuestion {
  const factory QuizQuestion({required String id, required String text, required List<QuizOption> options, String? imageUrl}) = _QuizQuestion;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => _$QuizQuestionFromJson(json);
}

/// Oynanacak yarışma. Mock `GET /buan/quizzes/active`; canlıda `BILGI_YARISMASI` görevi + `POST
/// buan/gorevler/{kod}/yarisma` oturumu ([id] görev kodu, token serviste tutulur). Hak yoksa ya da görev kilitliyse
/// sorusuz döner ([remainingThisWeek] 0, [lock] / [availableAgainAt] nedenini söyler).
@freezed
abstract class Quiz with _$Quiz {
  const factory Quiz({
    required String id,
    required String title,
    required int reward,

    /// Soru başına sayaç (canlı `soruSuresiSaniye`); ekran okuyucu ya da Kolay Mod açıkken ekran iki katını kullanır.
    @Default(15) int timeLimitSec,
    @Default(<QuizQuestion>[]) List<QuizQuestion> questions,

    /// Dönem hakkı (canlı `donemHakki`; "Haftada 2" → 2).
    @Default(2) int weeklyLimit,

    /// Bu dönemde kalan hak (canlı `donemHakki − donemdeTamamlanan`).
    @Default(0) int remainingThisWeek,
    DateTime? availableAgainAt,

    /// Sunucunun bir cevap için kabul ettiği üst süre (canlı `azamiCevapSaniye` = süre × 2 + 2); mock'ta yok.
    int? maxAnswerSec,

    /// Sunucu penceresindeki soru arası okuma payı (canlı `okumaPayiSaniye`): bir cevap, oturum başından ya da önceki
    /// cevaptan bu yana en çok `azamiCevapSaniye + okumaPayiSaniye` sn içinde gelmelidir. Yoksa ekran 15 sn sayar.
    int? readingAllowanceSec,

    /// Geçmek için gereken doğru sayısı (canlı `gecmeEsigi`); mock'ta yok (her bitiş ödüllü).
    int? passThreshold,

    /// Oturumun son geçerlilik anı (canlı `sonGecerlilikAni`); sonrasında cevap ve tamamlama kabul edilmez.
    DateTime? validUntil,

    /// Yarışma neden açılamıyor: dönem hakkı doldu ([BuanTaskLock.limit]) ya da yaş uygun değil ([BuanTaskLock.age]).
    @JsonKey(unknownEnumValue: BuanTaskLock.none) @Default(BuanTaskLock.none) BuanTaskLock lock,
  }) = _Quiz;

  factory Quiz.fromJson(Map<String, dynamic> json) => _$QuizFromJson(json);
}

/// Yarışma uçlarının hata kodları (sözleşme §6.10); servis ve ekran ortak kullanır.
abstract final class QuizCodes {
  /// İmza tutmuyor, oturum kapandı ya da yeni oturum başladı; istemcide açık oturum yokken de döner.
  static const invalid = 'buan.yarisma_gecersiz';

  /// `sonGecerlilikAni` geçti: yarışma yeniden başlatılır.
  static const expired = 'buan.yarisma_suresi_doldu';
  static const alreadyAnswered = 'buan.yarisma_zaten_cevaplandi';

  /// Günlük başlatma sınırı (429).
  static const dailyLimit = 'buan.yarisma_siniri';

  /// Yarışma şu an açılamıyor: anahtar ya da önbellek yok, havuzda yeterli soru yok (503).
  static const closed = 'buan.yarisma_kapali';
  static const periodFull = 'buan.donem_hakki_doldu';
  static const ageMismatch = 'buan.yas_uygun_degil';
  static const notLinked = 'buan.merkez_hesabi_yok';
  static const pointsOff = 'buan.puan_kapali';

  /// Hız sınırı (429, `Retry-After`).
  static const rateLimit = 'rate_limit.asildi';

  /// Bu kodlarda oturum kullanılamaz: ekran "yeniden başlat" önerir.
  static const sessionLost = {invalid, expired};
}

/// Mock `POST /buan/quizzes/{id}/answers`; canlı `POST …/yarisma/cevap` → `{dogru, dogruSecenek, aciklama, sureAsildi}`.
@freezed
abstract class QuizAnswerResult with _$QuizAnswerResult {
  const factory QuizAnswerResult({
    required String correctOptionId,

    /// Sunucu kararı. Yoksa seçilen ile [correctOptionId] karşılaştırılır.
    bool? correct,
    String? explanation,

    /// Soru başına puan; canlıda her zaman 0 (puan tamamlamada yazılır, [QuizResult.awarded]).
    @Default(0) int awarded,

    /// Sunucu süreyi aşılmış saydı (canlı `sureAsildi`): cevap yanlış sayıldı.
    @Default(false) bool timedOut,
  }) = _QuizAnswerResult;

  factory QuizAnswerResult.fromJson(Map<String, dynamic> json) => _$QuizAnswerResultFromJson(json);
}

/// Yarışma sonucu. Mock `POST /buan/quizzes/{id}/complete`; canlı `POST …/yarisma/tamamla` → `YarismaTamamlamaSonucu`
/// `{dogruSayisi, toplam, gecmeEsigi, gecti, tamamlama?}`. Geçemeyen denemede tamamlama yoktur: puan yazılmaz, dönem
/// hakkı tüketilmez.
@freezed
abstract class QuizResult with _$QuizResult {
  const factory QuizResult({
    /// Sunucunun saydığı doğrular (canlı `dogruSayisi`); yoksa ekran kendi saydığını gösterir.
    int? correct,
    int? total,
    int? passThreshold,

    /// Eşik geçildi mi (canlı `gecti`); yoksa eşikten hesaplanır, eşik de yoksa geçti sayılır.
    bool? passed,

    /// Yazılan ya da kısa süre içinde yazılacak BU'AN (canlı `tamamlama.tutar`, `YAZILDI` | `YAZILACAK`).
    @Default(0) int awarded,

    /// Geçti ama puan merkeze henüz yazılamadı (canlı `tamamlama.durum` `YAZILAMADI`; yeniden denenir).
    @Default(false) bool pending,

    /// Görevin bir sonraki yapılabileceği an (canlı `tamamlama.sonrakiZaman`).
    DateTime? nextAvailableAt,
  }) = _QuizResult;

  factory QuizResult.fromJson(Map<String, dynamic> json) => _$QuizResultFromJson(json);
}
