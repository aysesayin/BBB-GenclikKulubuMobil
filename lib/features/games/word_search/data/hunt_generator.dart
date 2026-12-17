import 'hunt_puzzle.dart';
import 'hunt_themes.dart';

/// Günün Kelime Avı bulmacasını kurar: herkese aynı gün aynı tema, aynı kelimeler ve aynı ızgara.
///
/// Tema gün sırasına göre döner (her [HuntTheme] döngüde bir kez, ardışık iki gün aynı tema gelmez). Kelimeler
/// temadan seçilir, en uzundan başlayarak yerleşir; her kelime için en az kullanılan yön seçilir (ızgarada yatay,
/// dikey ve çapraz karışık olur). Kelimeler aynı harfte kesişebilir ama aynı doğrultuda üst üste binmez. Boş hücreler
/// rastgele harfle dolar; sonunda her kelimenin ızgarada sekiz yönün hepsinde tam bir kez geçtiği doğrulanır (yoksa
/// yeniden dener). Rastgelelik kendi tohumlu üretecinden: platformdan ve Dart sürümünden bağımsız aynı sonuç.
abstract final class HuntGenerator {
  static const size = 8;
  static const wordCount = 7;

  /// Izgarada en az bu kadar farklı yön (yatay, dikey, iki çapraz) kullanılır.
  static const minDirections = 3;

  /// Günün teması ([dayNumber]: `dayNumberOf`).
  static HuntTheme themeOf(int dayNumber) {
    final n = HuntTheme.values.length;
    final cycle = (dayNumber / n).floor();
    final order = _cycleOrder(cycle);
    // Döngü başı önceki döngünün son temasıysa ilk ikisi yer değiştirir (son eleman değişmez: önceki döngü sabit).
    if (order.first == _cycleOrder(cycle - 1).last) {
      final t = order[0];
      order[0] = order[1];
      order[1] = t;
    }
    return HuntTheme.values[order[dayNumber - cycle * n]];
  }

  static List<int> _cycleOrder(int cycle) =>
      _shuffle([for (var i = 0; i < HuntTheme.values.length; i++) i], _Rng(cycle * 7919 + 101));

  /// Günün bulmacası. [language] `en` değilse Türkçe.
  static HuntPuzzle forDay(int dayNumber, String language) {
    final lang = HuntThemes.languageOf(language);
    final theme = themeOf(dayNumber);
    final rng = _Rng(dayNumber * 104729 + (lang == 'en' ? 57 : 13));
    final all = HuntThemes.wordsOf(theme, lang);
    final alphabet = HuntThemes.alphabetOf(lang);
    // Önce en az [minDirections] yönün kullanıldığı yerleşim aranır; bulunamazsa (pratikte olmaz) yön şartı aranmaz.
    for (final need in [minDirections, 1]) {
      for (var round = 0; round < 200; round++) {
        final words = _pick(all, rng);
        final placed = _place(words, rng);
        if (placed == null) continue;
        final (grid, placements) = placed;
        if (placements.map((p) => p.dir).toSet().length < need) continue;
        // Liste ızgaradaki yerleşim sırasıyla değil, karışık sırayla gösterilir.
        final listed = _shuffle(placements, rng);
        final pool = [...alphabet, for (final w in words) ...w.split('')];
        for (var fill = 0; fill < 20; fill++) {
          final letters = [for (final x in grid) x ?? pool[rng.next(pool.length)]];
          if (words.every((w) => HuntPuzzle.occurrences(letters, size, w) == 1)) {
            return HuntPuzzle(theme: theme, language: lang, size: size, letters: letters, placements: listed);
          }
        }
      }
    }
    // Buraya gelinmez (test üç yılın her gününü iki dilde doğrular).
    throw StateError('Kelime Avı: $dayNumber. gün için yerleşim bulunamadı.');
  }

  /// Temadan [wordCount] kelime: biri ötekinin içinde (tersten de) geçmesin.
  static List<String> _pick(List<String> all, _Rng rng) {
    final picked = <String>[];
    for (final w in _shuffle(all, rng)) {
      if (picked.length == wordCount) break;
      final rev = w.split('').reversed.join();
      final clash = picked.any((p) => p.contains(w) || w.contains(p) || p.contains(rev) || rev.contains(p));
      if (!clash) picked.add(w);
    }
    return picked;
  }

  static (List<String?>, List<HuntPlacement>)? _place(List<String> words, _Rng rng) {
    final grid = List<String?>.filled(size * size, null);
    final dirOf = List<HuntDir?>.filled(size * size * HuntDir.values.length, null);
    final used = List<int>.filled(HuntDir.values.length, 0);
    final placements = <HuntPlacement>[];
    final ordered = [...words]..sort((a, b) => b.length.compareTo(a.length));
    for (final w in ordered) {
      final options = <HuntPlacement>[];
      for (final d in HuntDir.values) {
        for (var r = 0; r < size; r++) {
          for (var c = 0; c < size; c++) {
            final p = HuntPlacement(word: w, start: HuntCell(r, c), dir: d);
            if (_fits(p, grid, dirOf)) options.add(p);
          }
        }
      }
      if (options.isEmpty) return null;
      // En az kullanılan yönler önce: yatay, dikey ve çapraz karışık gelsin.
      final least = options.map((o) => used[o.dir.index]).reduce((a, b) => a < b ? a : b);
      final best = options.where((o) => used[o.dir.index] == least).toList();
      final p = best[rng.next(best.length)];
      used[p.dir.index]++;
      for (final (i, cell) in p.cells.indexed) {
        final k = cell.row * size + cell.col;
        grid[k] = w[i];
        dirOf[k * HuntDir.values.length + p.dir.index] = p.dir;
      }
      placements.add(p);
    }
    return (grid, placements);
  }

  /// Izgaraya sığar, dolu hücrede yalnız aynı harfle kesişir, aynı doğrultudaki kelimeyle üst üste binmez.
  static bool _fits(HuntPlacement p, List<String?> grid, List<HuntDir?> dirOf) {
    final end = p.end;
    if (end.row < 0 || end.row >= size || end.col < 0 || end.col >= size) return false;
    for (final (i, cell) in p.cells.indexed) {
      final k = cell.row * size + cell.col;
      final x = grid[k];
      if (x != null && x != p.word[i]) return false;
      if (dirOf[k * HuntDir.values.length + p.dir.index] != null) return false;
    }
    return true;
  }

  static List<T> _shuffle<T>(List<T> xs, _Rng rng) {
    final out = [...xs];
    for (var i = out.length - 1; i > 0; i--) {
      final j = rng.next(i + 1);
      final t = out[i];
      out[i] = out[j];
      out[j] = t;
    }
    return out;
  }
}

/// Park–Miller (MINSTD) üreteci: çarpım 2^53'ün altında kalır, web dahil her yerde aynı dizi.
class _Rng {
  _Rng(int seed) : _s = seed % _m == 0 ? 1 : seed % _m;

  static const _m = 2147483647;
  int _s;

  int next(int max) {
    _s = _s * 48271 % _m;
    return _s % max;
  }
}
