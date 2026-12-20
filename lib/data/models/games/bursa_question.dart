/// "Bursa Bilgi Yarışması" gömülü soru bankasının sorusu (`bursaQuestions`): yalnız demo (mock) modunda oynanır. Canlıda
/// oyun sunucu turuyla (`QuizTour`, `icerik/bilgi-yarismasi/tur`) oynanır; banka hiç kullanılmaz (ortak karar 0048).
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
}
