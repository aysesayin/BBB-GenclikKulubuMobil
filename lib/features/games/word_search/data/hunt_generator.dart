import 'hunt_puzzle.dart';
import 'hunt_themes.dart';

/// Günün Kelime Avı bulmacasını kurar: herkese aynı gün aynı tema, aynı kelimeler ve aynı ızgara.
///
/// Tema gün sırasına göre döner (her [HuntTheme] döngüde bir kez, ardışık iki gün aynı tema gelmez). Günün
/// [wordCount] kelimesi temanın havuzundan seçilir ([HuntThemes.wordsOf]); tema her geldiğinde bir önceki gelişindeki
/// kelimelerin hiçbiri çıkmaz, aynı yedili pratikte hiç tekrar etmez (bkz. [_daySet]). Seçimde bir kelime
/// ötekinin içinde (tersten de) geçmez.
///
/// Kelimeler en uzundan başlayarak yerleşir; her kelime için en az kullanılan yön seçilir (ızgarada yatay, dikey ve
/// çapraz karışık olur). Kelimeler aynı harfte kesişebilir ama aynı doğrultuda üst üste binmez. Boş hücreler rastgele
/// harfle dolar; sonunda her kelimenin ızgarada sekiz yönün hepsinde tam bir kez geçtiği doğrulanır (yoksa yeniden
/// dener). Rastgelelik kendi tohumlu üretecinden: platformdan ve Dart sürümünden bağımsız aynı sonuç.
///
/// [poolStart] öncesi günler eski kurulumla birebir aynı kalır (o günlerin kayıtlı ilerlemesi bozulmasın): ilk
/// [HuntThemes.legacyThemeCount] tema kendi döngüsünde, temanın ilk [HuntThemes.legacyWordCount] kelimesinden
/// rastgele seçim.
abstract final class HuntGenerator {
  static const size = 8;
  static const wordCount = 7;

  /// Izgarada en az bu kadar farklı yön (yatay, dikey, iki çapraz) kullanılır.
  static const minDirections = 3;

  /// Büyük havuzun ilk günü: 2026-12-18 (`dayNumberOf`).
  static const poolStart = 351;

  /// Günün teması ([dayNumber]: `dayNumberOf`).
  static HuntTheme themeOf(int dayNumber) {
    if (dayNumber < poolStart) return _legacyThemeOf(dayNumber);
    final n = HuntTheme.values.length;
    final cycle = (dayNumber - poolStart) ~/ n;
    final order = _cycleOrder(cycle);
    // Döngü başı önceki günün temasıysa ilk ikisi yer değiştirir (son eleman değişmez: önceki döngü sabit).
    final before = cycle == 0 ? _legacyThemeOf(poolStart - 1).index : _cycleOrder(cycle - 1).last;
    if (order.first == before) _swapFirstTwo(order);
    return HuntTheme.values[order[dayNumber - poolStart - cycle * n]];
  }

  static List<int> _cycleOrder(int cycle) =>
      _shuffle([for (var i = 0; i < HuntTheme.values.length; i++) i], _Rng(cycle * 7919 + 202));

  /// [poolStart] öncesi: ilk [HuntThemes.legacyThemeCount] tema, eski döngü (değiştirmeyin).
  static HuntTheme _legacyThemeOf(int dayNumber) {
    const n = HuntThemes.legacyThemeCount;
    final cycle = (dayNumber / n).floor();
    final order = _legacyCycleOrder(cycle);
    if (order.first == _legacyCycleOrder(cycle - 1).last) _swapFirstTwo(order);
    return HuntTheme.values[order[dayNumber - cycle * n]];
  }

  static List<int> _legacyCycleOrder(int cycle) =>
      _shuffle([for (var i = 0; i < HuntThemes.legacyThemeCount; i++) i], _Rng(cycle * 7919 + 101));

  static void _swapFirstTwo(List<int> order) {
    final t = order[0];
    order[0] = order[1];
    order[1] = t;
  }

  /// Günün bulmacası. [language] `en` değilse Türkçe.
  static HuntPuzzle forDay(int dayNumber, String language) {
    final lang = HuntThemes.languageOf(language);
    final theme = themeOf(dayNumber);
    final rng = _Rng(dayNumber * 104729 + (lang == 'en' ? 57 : 13));
    final all = HuntThemes.wordsOf(theme, lang);
    if (dayNumber >= poolStart) {
      final words = _daySet(theme, lang, (dayNumber - poolStart) ~/ HuntTheme.values.length);
      final puzzle = _build(theme, lang, rng, () => words, const [minDirections]);
      if (puzzle != null) return puzzle;
      // Günün kümesi yerleşmezse (20 yıllık denemede hiç olmadı) temadan rastgele küme denenir.
    }
    final pool = dayNumber < poolStart ? all.sublist(0, HuntThemes.legacyWordCount) : all;
    final puzzle = _build(theme, lang, rng, () => _pick(_shuffle(pool, rng)), const [minDirections, 1]);
    if (puzzle != null) return puzzle;
    // Buraya gelinmez (test üç yılın her gününü iki dilde doğrular).
    throw StateError('Kelime Avı: $dayNumber. gün için yerleşim bulunamadı.');
  }

  /// Kelimeleri ([words] her denemede bir küme verir) ızgaraya yerleştirir; olmazsa null. Önce en az [needs]'in ilki
  /// kadar yönün kullanıldığı yerleşim aranır, bulunamazsa sıradaki şartla.
  static HuntPuzzle? _build(HuntTheme theme, String lang, _Rng rng, List<String> Function() words, List<int> needs) {
    final alphabet = HuntThemes.alphabetOf(lang);
    for (final need in needs) {
      for (var round = 0; round < 200; round++) {
        final picked = words();
        final placed = _place(picked, rng);
        if (placed == null) continue;
        final (grid, placements) = placed;
        if (placements.map((p) => p.dir).toSet().length < need) continue;
        // Liste ızgaradaki yerleşim sırasıyla değil, karışık sırayla gösterilir.
        final listed = _shuffle(placements, rng);
        final pool = [...alphabet, for (final w in picked) ...w.split('')];
        for (var fill = 0; fill < 20; fill++) {
          final letters = [for (final x in grid) x ?? pool[rng.next(pool.length)]];
          if (picked.every((w) => HuntPuzzle.occurrences(letters, size, w) == 1)) {
            return HuntPuzzle(theme: theme, language: lang, size: size, letters: letters, placements: listed);
          }
        }
      }
    }
    return null;
  }

  /// Temanın [visit]. gelişinin ([poolStart]'tan bu yana; tema her döngüde bir kez gelir) kelimeleri.
  ///
  /// Havuz her "devir"de tohumlu karışır ve temanın art arda `havuz / 7` gelişine yedişer kelimelik ayrı dilimlere
  /// dağılır ([_deal]): bir devirde aynı kelime iki kez çıkmaz. Devrin ilk diliminde bir önceki devrin son
  /// dilimindeki kelimeler yer almaz ([_freshen]); böylece tema her geldiğinde bir önceki gelişinin kelimeleri çıkmaz.
  static List<String> _daySet(HuntTheme theme, String lang, int visit) {
    final pool = HuntThemes.wordsOf(theme, lang);
    final perDeal = pool.length ~/ wordCount;
    final deal = visit ~/ perDeal;
    final slots = _deal(theme, lang, deal, pool);
    if (deal > 0) _freshen(slots, _deal(theme, lang, deal - 1, pool).last.toSet());
    final day = slots[visit % perDeal];
    // Havuzda iç içe kelime yok (test denetler); olsaydı yerine devrin sıradaki kelimesi gelirdi.
    return _pick([
      ...day,
      for (final s in slots)
        for (final w in s)
          if (!day.contains(w)) w,
    ]);
  }

  /// Devrin dilimleri: karışımın son `7 × dilim` kelimesi uzundan kısaya (eşitte karışık sırayla) dizilir ve yılan
  /// sırasıyla (0, 1, …, n−1, n−1, …, 0, 0, 1, …) dağıtılır: her dilime benzer uzunlukta kelimeler düşer, tek günde uzun
  /// kelime yığılmaz (yığılınca kelimeler ızgarada tek yöne diziliyor). Baştaki artanlar bu devirde çıkmaz. Son dilim
  /// yalnız bu devrin karışımına bağlıdır ([_freshen] ona dokunmaz).
  static List<List<String>> _deal(HuntTheme theme, String lang, int deal, List<String> pool) {
    final n = pool.length ~/ wordCount;
    final deck = _deck(theme, lang, deal, pool);
    final dealt = [...deck.sublist(deck.length - n * wordCount).indexed]
      ..sort((a, b) => a.$2.length != b.$2.length ? b.$2.length.compareTo(a.$2.length) : a.$1.compareTo(b.$1));
    final slots = [for (var s = 0; s < n; s++) <String>[]];
    for (final (k, (_, w)) in dealt.indexed) {
      final pos = k % n;
      slots[(k ~/ n).isEven ? pos : n - 1 - pos].add(w);
    }
    return slots;
  }

  /// İlk dilimdeki [last] kelimelerini (önceki devrin son dilimi) ara dilimlerdeki uzunluğu en yakın başka kelimeyle
  /// değiştirir; eşitlikte [last]'tan en az kelime taşıyan dilim seçilir (hepsi bir dilime toplanıp aynı yediliyi
  /// kurmasın). Son dilime dokunmaz. Yer hep bulunur: [last] yedi kelime, ara dilimlerde en az yedi yer var.
  static void _freshen(List<List<String>> slots, Set<String> last) {
    final first = slots.first;
    for (var i = 0; i < first.length; i++) {
      if (!last.contains(first[i])) continue;
      (int, int)? best;
      (int, int)? bestScore;
      for (var s = 1; s < slots.length - 1; s++) {
        final held = slots[s].where(last.contains).length;
        for (var j = 0; j < slots[s].length; j++) {
          if (last.contains(slots[s][j])) continue;
          final score = ((slots[s][j].length - first[i].length).abs(), held);
          if (bestScore == null || score.$1 < bestScore.$1 || (score.$1 == bestScore.$1 && score.$2 < bestScore.$2)) {
            best = (s, j);
            bestScore = score;
          }
        }
      }
      if (best == null) return;
      final (s, j) = best;
      final t = first[i];
      first[i] = slots[s][j];
      slots[s][j] = t;
    }
  }

  static List<String> _deck(HuntTheme theme, String lang, int deal, List<String> pool) =>
      _shuffle(pool, _Rng((((theme.index + 1) * 1009 + deal) * 2 + (lang == 'en' ? 1 : 0)) * 7919 + 303));

  /// [w], seçilmiş kelimelerden birinin içinde geçiyor ya da birini içeriyor mu (tersten okunuşu da).
  static bool _clashes(List<String> picked, String w) {
    final rev = w.split('').reversed.join();
    return picked.any((p) => p.contains(w) || w.contains(p) || p.contains(rev) || rev.contains(p));
  }

  /// Sıradaki kelimelerden ilk [wordCount] tanesi: biri ötekinin içinde (tersten de) geçen atlanır.
  static List<String> _pick(List<String> ordered) {
    final picked = <String>[];
    for (final w in ordered) {
      if (picked.length == wordCount) break;
      if (!_clashes(picked, w)) picked.add(w);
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
