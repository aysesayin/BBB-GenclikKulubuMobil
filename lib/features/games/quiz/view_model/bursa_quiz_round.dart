import '../../../../core/network/app_exception.dart';
import '../../../../data/models/games/quiz_tour.dart';
import '../data/bursa_questions.dart';

/// Bir soru: soru + şıkların gösterim sırası ([order][slot] = sorudaki şık indeksi).
///
/// Demo bankasında doğru şık bilinir ve şıklar cihazda karıştırılır. Canlı turda ([BursaQuizRound.tour]) şıklar
/// sunucunun sırasıyla gelir, her biri kimliğiyle ([optionIds]) tanınır; doğru şık denetimden önce bilinmez
/// ([correctSlot] -1).
class BursaQuizRound {
  const BursaQuizRound(this.question, this.order, {this.optionIds});

  factory BursaQuizRound.tour(QuizTourQuestion q) {
    final texts = [for (final o in q.options) o.text];
    return BursaQuizRound(
      BursaQuestion(id: q.id, textTr: q.text, textEn: q.text, optionsTr: texts, optionsEn: texts, correct: -1, infoTr: '', infoEn: ''),
      [for (var i = 0; i < texts.length; i++) i],
      optionIds: [for (final o in q.options) o.id],
    );
  }

  final BursaQuestion question;
  final List<int> order;

  /// Canlı turda ekrandaki sıraya göre şık kimlikleri (`secenekler[].id`); demo bankasında null.
  final List<String>? optionIds;

  /// Doğru şıkkın ekrandaki yeri; canlı turda denetimden önce -1.
  int get correctSlot => order.indexOf(question.correct);

  /// Ekrandaki sıraya göre şık metinleri.
  List<String> options({required bool en}) {
    final all = question.options(en: en);
    return [for (final i in order) all[i]];
  }
}

/// Canlı turun hata durumları (web `docs/entegrasyon/mobil-bilgi-yarismasi.md` §2.4).
enum QuizProblem {
  /// Ağ / sunucu hatası: seçilen şık kilitli kalır, "yeniden gönder" aynı şıkla gider.
  network,

  /// 429 `rate_limit.asildi`: `Retry-After` dolunca yeniden denenir.
  rateLimited,

  /// 429 `icerik.bilgi_yarismasi_tur_siniri`: günlük tur hakkı doldu.
  dailyLimit,

  /// 404 `…_tur_yok`, 422 `…_tur_bitti`, `…_soru_turda_degil`, `…_sik_gecersiz` (ve 400): tur düştü, yeni tur önerilir.
  tourLost,

  /// 409 `…_zaten_denetlendi`: soru bu turda cevaplanmış sayılır, ilerlenir.
  alreadyChecked,

  /// 503 `icerik.bilgi_yarismasi_kapali`: oyun kapalı ekranı.
  closed;

  static const closedCode = 'icerik.bilgi_yarismasi_kapali';
  static const dailyLimitCode = 'icerik.bilgi_yarismasi_tur_siniri';

  static QuizProblem of(AppException e) => switch (e) {
    ConflictException() => alreadyChecked,
    MaintenanceException(code: closedCode) => closed,
    RateLimitException(code: dailyLimitCode) => dailyLimit,
    RateLimitException() => rateLimited,
    NotFoundException() || ValidationException() => tourLost,
    _ => network,
  };

  /// Aynı istek yeniden gönderilebilir mi (şık ya da başlatma).
  bool get retryable => this == network || this == rateLimited;
}
