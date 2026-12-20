/// "Bursa Bilgi Yarışması" sorusu. Canlıda `GET icerik/bilgi-yarismasi/sorular` havuzundan rastgele gelir; demo modunda
/// sunucu yetmezse uygulamayla gelen soru bankası (`bursaQuestions`) kullanılır (canlıda hiç kullanılmaz, ortak karar
/// 0048).
class BursaQuestion {
  const BursaQuestion({
    required this.id,
    required this.textTr,
    required this.textEn,
    required this.optionsTr,
    required this.optionsEn,
    required this.correct,
    required this.infoTr,
    required this.infoEn,
  });

  final String id;
  final String textTr, textEn;

  /// Her zaman 4 şık; [correct] doğru şıkkın indeksi (karıştırmadan önceki sıra).
  final List<String> optionsTr, optionsEn;
  final int correct;

  /// Cevaptan sonra gösterilen kısa açıklama.
  final String infoTr, infoEn;

  String text({required bool en}) => en ? textEn : textTr;
  List<String> options({required bool en}) => en ? optionsEn : optionsTr;
  String info({required bool en}) => en ? infoEn : infoTr;

  /// Sunucu sorusu tek dilde gelir (istenen `dil`); iki dil alanına da aynı metin yazılır.
  /// Eksik ya da bozuk soru (4 şık değil, doğru şık sınır dışı) null döner ve atlanır. Sunucu D3'ten beri
  /// `dogruSecenek` göndermez (cevap anahtarı yalnız puanlı BU'AN yarışmasında, cevaptan sonra): bu sorular cihazda
  /// denetlenemediği için atlanır ve canlıda oyun kapalı görünür.
  static BursaQuestion? fromLive(Map<String, dynamic> j) {
    final text = '${j['soru'] ?? ''}'.trim();
    final options = [for (final o in (j['secenekler'] as List?) ?? const []) '$o'.trim()];
    final correct = (j['dogruSecenek'] as num?)?.toInt() ?? -1;
    if (text.isEmpty || options.length != 4 || options.any((o) => o.isEmpty) || correct < 0 || correct > 3) return null;
    final info = '${j['aciklama'] ?? ''}'.trim();
    return BursaQuestion(id: '${j['id']}', textTr: text, textEn: text, optionsTr: options, optionsEn: options, correct: correct, infoTr: info, infoEn: info);
  }
}
