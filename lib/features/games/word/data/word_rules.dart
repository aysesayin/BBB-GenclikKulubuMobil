import '../../../../core/utils/day_key.dart' show dayEpoch, dayNumberOf;
import 'word_list.dart';

export '../../../../core/utils/day_key.dart' show dayKeyOf, dayNumberOf;
export '../../../../core/utils/formatters.dart' show trUpper;

/// Günün Kelimesi kuralları: harf sayısı, Türkçe alfabe, büyük harf çevirimi, tahmin değerlendirmesi ve günün kelimesi.
abstract final class WordRules {
  static const length = 5;
  static const maxGuesses = 6;

  /// Kolay Mod'da aynı kelime için daha çok hak.
  static const maxGuessesEasy = 8;

  /// Türk alfabesinin 29 harfi (Q, W, X yok).
  static const alphabet = 'ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ';

  /// Gün sayımının başlangıcı (yerel takvim günü); ortak [dayEpoch] ile aynı.
  static final epoch = dayEpoch;
}

/// Bir harfin değerlendirme sonucu. Sıra önemli: klavyede en iyi bilgi kalır (isabet > var > yok).
enum LetterState { absent, present, hit }

/// Tek karakter Türk alfabesinden mi (büyük harfe çevrildikten sonra)?
bool isTurkishLetter(String ch) => ch.length == 1 && WordRules.alphabet.contains(ch);

/// Standart iki geçişli değerlendirme: önce tam isabetler, sonra kalan harf sayılarıyla "var".
/// Tekrar eden harflerde cevaptaki adetten fazlası "yok" sayılır.
List<LetterState> evaluateGuess(String guess, String answer) {
  final g = guess.split('');
  final a = answer.split('');
  assert(g.length == a.length, 'Tahmin ve cevap aynı uzunlukta olmalı');
  final out = List.filled(g.length, LetterState.absent);
  final left = <String, int>{};
  for (var i = 0; i < g.length; i++) {
    if (g[i] == a[i]) {
      out[i] = LetterState.hit;
    } else {
      left[a[i]] = (left[a[i]] ?? 0) + 1;
    }
  }
  for (var i = 0; i < g.length; i++) {
    if (out[i] == LetterState.hit) continue;
    final n = left[g[i]] ?? 0;
    if (n > 0) {
      out[i] = LetterState.present;
      left[g[i]] = n - 1;
    }
  }
  return out;
}

/// Herkese aynı gün aynı kelime: gün sayısı mod liste uzunluğu.
String dailyAnswer(DateTime local, {List<String> answers = DailyWordList.answers}) {
  final n = dayNumberOf(local) % answers.length; // Dart'ta % pozitif bölende negatif vermez.
  return answers[n];
}

/// Ertesi günün yerel gece yarısı (yeni kelimenin geldiği an).
DateTime nextWordAt(DateTime local) => DateTime(local.year, local.month, local.day + 1);
