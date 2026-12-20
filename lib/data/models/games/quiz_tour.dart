/// Puansız Bilgi Yarışması turu (`POST icerik/bilgi-yarismasi/tur`; web `docs/entegrasyon/mobil-bilgi-yarismasi.md` §2).
/// Sorular sunucunun seçtiği sırayla, şıklar tura özgü karışık sırayla gelir; doğru şık ve açıklama yanıtta YOK, şık
/// seçilince denetimle ([QuizCheck]) döner.
class QuizTour {
  const QuizTour({required this.id, required this.questions, this.expiresAt});

  /// `turId`: misafir turunun tek erişim anahtarı. Yalnız denetim gövdesinde gider; adrese konmaz, loglanmaz.
  final String id;
  final List<QuizTourQuestion> questions;

  /// `sonGecerlilikAni` (başlangıç + 30 dk); sonra denetim 422 `…_tur_bitti`.
  final DateTime? expiresAt;

  /// Bozuk soru (metinsiz, şıkkı eksik ya da kimliksiz) atlanır; sıra korunur.
  static QuizTour fromLive(Map<String, dynamic> j) => QuizTour(
    id: '${j['turId'] ?? ''}',
    questions: [
      for (final q in (j['sorular'] as List?) ?? const <Object?>[])
        if (q is Map) ?QuizTourQuestion.fromLive(q.cast<String, dynamic>()),
    ],
    expiresAt: j['sonGecerlilikAni'] is String ? DateTime.tryParse(j['sonGecerlilikAni'] as String) : null,
  );
}

/// Turdaki soru: kalıcı kimlik (`id`) ve gösterim sırasındaki şıklar.
class QuizTourQuestion {
  const QuizTourQuestion({required this.id, required this.text, required this.options});

  final String id;

  /// Turun dilinde (`dil`) soru metni.
  final String text;

  /// Ekrandaki sıra = dizi sırası. Şık kimliğiyle tanınır, konumla değil.
  final List<QuizTourOption> options;

  static QuizTourQuestion? fromLive(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final text = '${j['soru'] ?? ''}'.trim();
    final options = [
      for (final o in (j['secenekler'] as List?) ?? const <Object?>[])
        if (o is Map) QuizTourOption(id: '${o['id'] ?? ''}'.trim(), text: '${o['metin'] ?? ''}'.trim()),
    ];
    final valid = id.isNotEmpty && text.isNotEmpty && options.length >= 2 && options.every((o) => o.id.isNotEmpty && o.text.isNotEmpty);
    return valid ? QuizTourQuestion(id: id, text: text, options: options) : null;
  }
}

/// Şık (`secenekler[]`): kararlı kimlik (`sikId`) ve metin.
class QuizTourOption {
  const QuizTourOption({required this.id, required this.text});

  final String id, text;
}

/// Denetim sonucu (`POST …/tur/denetim`).
class QuizCheck {
  const QuizCheck({required this.correct, required this.correctOptionId, this.explanation});

  factory QuizCheck.fromLive(Map<String, dynamic> j) {
    final info = '${j['aciklama'] ?? ''}'.trim();
    return QuizCheck(correct: j['dogruMu'] == true, correctOptionId: '${j['dogruSikId'] ?? ''}', explanation: info.isEmpty ? null : info);
  }

  /// Seçilen şık doğru mu (`dogruMu`).
  final bool correct;

  /// Doğru şıkkın kimliği (`dogruSikId`): yanlışta doğruyu işaretlemek için.
  final String correctOptionId;

  /// Kısa bilgi (`aciklama`); boşsa null → bilgi kutusu çizilmez.
  final String? explanation;
}
