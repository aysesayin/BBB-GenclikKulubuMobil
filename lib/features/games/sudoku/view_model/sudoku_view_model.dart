import 'dart:async';

import '../../../../core/utils/day_key.dart' show dayNumberOf;
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../view_model/daily_game_view_model.dart';
import '../data/sudoku_generator.dart';
import '../data/sudoku_rules.dart';

/// Mini Sudoku: günün 6×6 bulmacası (herkese aynı gün aynı). Kişi kare seçer, alttaki tuşlarla rakam ya da (Not
/// modunda) küçük aday notu yazar. Oyunda hata sınırı yok; çakışan rakamlar işaretlenir, ızgara doğru dolunca biter.
///
/// "Doğru" şartı (karar 17 Ara, panelden): çözüldü ve hatalı giriş sayısı ([mistakes]) en çok [threshold]. Şart yalnız
/// turdaki doğru/kaçtı'yı (`GameFinish.success`) belirler; oyun aynı oynanır. Hatalı giriş: yazıldığı anda aynı satır,
/// sütun ya da kutudaki bir rakamla çakışan rakam (çakışma ekranda zaten kırmızı görünür; çözümle karşılaştırılmaz ki
/// sayaç gizli ipucu vermesin). Not yazmak, silmek, aynı rakamı yeniden yazmak sayılmaz.
///
/// Girilen rakamlar, notlar, düzeltme / hata / not sayıları ve süre güne özgü kayıtta tutulur. Süre yalnız ekran açıkken
/// işler: ekran arka plana geçince [pauseClock], dönünce [resumeClock]; ekran kapanınca da kaydedilir.
class SudokuViewModel extends DailyGameViewModel {
  SudokuViewModel(super.repo, super.store, {super.clock, SudokuPuzzle Function(int dayNumber)? puzzleFor, int? threshold})
    : _puzzleFor = puzzleFor ?? SudokuGenerator.daily,
      _panelThreshold = _limits.clamp(threshold),
      super(gameId: GameIds.sudoku, storagePrefix: storagePrefixValue) {
    startDay();
  }

  static const storagePrefixValue = 'user.game.sudoku.';
  static const _cells = SudokuRules.cells;
  static final _limits = GameThreshold.defaults[GameIds.sudoku]!;

  final SudokuPuzzle Function(int dayNumber) _puzzleFor;

  /// Panelin şu anki eşiği (sınırlara kırpılmış; verilmezse varsayılan).
  final int _panelThreshold;

  /// Gün bittiğinde geçerli olan eşik (kayıtta): panel sonradan değişse de biten günün sonucu aynı kalır.
  int? _finishThreshold;

  late SudokuPuzzle _puzzle;
  List<int> _entries = List.filled(_cells, 0);
  List<int> _notes = List.filled(_cells, 0);
  Set<int> _conflicts = const {};
  int? _selected;
  bool _notesMode = false;
  int _moves = 0;
  int _fixes = 0;
  int _mistakes = 0;
  int _noteCount = 0;
  int _elapsedMs = 0;
  DateTime? _runningSince;
  int? _durationMs;
  bool _solved = false;

  SudokuPuzzle get puzzle => _puzzle;

  @override
  bool get finished => _solved;

  /// Seçili kare (çözülünce null).
  int? get selected => _selected;
  bool get notesMode => _notesMode;

  /// Yazılan rakam sayısı (her yazış bir hamle).
  int get moves => _moves;

  /// Silinen ya da başka rakamla değiştirilen rakam sayısı.
  int get fixes => _fixes;

  /// Hatalı giriş sayısı: yazıldığı anda çakışan rakamlar (bkz. sınıf belgesi).
  int get mistakes => _mistakes;

  /// "Doğru" şartı: en çok kaç hatalı giriş (biten günde o günkü eşik).
  int get threshold => _finishThreshold ?? _panelThreshold;

  /// Turda doğru sayılır: çözüldü ve hata eşiği aşılmadı.
  bool get success => _solved && _mistakes <= threshold;

  /// Eklenen not sayısı.
  int get noteCount => _noteCount;

  bool isGiven(int i) => _puzzle.givens[i] != 0;

  /// Karedeki rakam (ipucu ya da kişinin yazdığı); 0 → boş.
  int valueAt(int i) => isGiven(i) ? _puzzle.givens[i] : _entries[i];

  /// Boş karedeki notlar (artan sıralı rakamlar).
  List<int> notesAt(int i) => [
    for (var d = 1; d <= SudokuRules.size; d++)
      if (_notes[i] & (1 << (d - 1)) != 0) d,
  ];

  /// Şu anki ızgara (ipuçları + yazılanlar).
  List<int> get grid => [for (var i = 0; i < _cells; i++) valueAt(i)];

  /// Aynı satır, sütun ya da kutuda eşi olan kareler.
  Set<int> get conflicts => _conflicts;
  bool isConflict(int i) => _conflicts.contains(i);

  int get filledCount => grid.where((v) => v != 0).length;
  bool get isFull => filledCount == _cells;

  /// Seçili karenin satırında, sütununda ya da kutusunda (kendisi değil).
  bool isPeerOfSelected(int i) => switch (_selected) {
    final s? => SudokuRules.arePeers(s, i),
    null => false,
  };

  /// Seçili karedeki rakamın öteki kareleri.
  bool sameDigitAsSelected(int i) {
    final s = _selected;
    if (s == null || s == i) return false;
    final v = valueAt(s);
    return v != 0 && valueAt(i) == v;
  }

  /// [digit] altı karede çakışmasız yerleşti (tuş "tamam" görünür).
  bool digitDone(int digit) {
    var n = 0;
    for (var i = 0; i < _cells; i++) {
      if (valueAt(i) == digit && !_conflicts.contains(i)) n++;
    }
    return n >= SudokuRules.size;
  }

  /// Oyun süresi: çözülünce sabit; değilse ekranın açık kaldığı toplam süre.
  Duration get elapsed {
    if (_durationMs case final d?) return Duration(milliseconds: d);
    final since = _runningSince;
    // Üst sınır yok: `1 << 40` web'de (32 bit kaydırma) 0 olur, süre hep 0:00 kalırdı.
    final ms = since == null ? 0 : now.difference(since).inMilliseconds;
    final running = ms < 0 ? 0 : ms;
    return Duration(milliseconds: _elapsedMs + running);
  }

  @override
  void resetDay() {
    _puzzle = _puzzleFor(dayNumberOf(now));
    _entries = List.filled(_cells, 0);
    _notes = List.filled(_cells, 0);
    _conflicts = const {};
    _notesMode = false;
    _moves = 0;
    _fixes = 0;
    _mistakes = 0;
    _noteCount = 0;
    _elapsedMs = 0;
    _runningSince = now;
    _durationMs = null;
    _solved = false;
    _finishThreshold = null;
    _selected = _firstEmpty();
  }

  @override
  void restore(Map<String, dynamic> json) {
    if (json['entries'] case final List<dynamic> xs when xs.length == _cells) {
      for (var i = 0; i < _cells; i++) {
        if (xs[i] case final int v when v >= 0 && v <= SudokuRules.size && !isGiven(i)) _entries[i] = v;
      }
    }
    if (json['notes'] case final List<dynamic> xs when xs.length == _cells) {
      for (var i = 0; i < _cells; i++) {
        if (xs[i] case final int m when valueAt(i) == 0) _notes[i] = m & SudokuRules.allDigits;
      }
    }
    int count(String key) => switch (json[key]) {
      final int n when n >= 0 => n,
      _ => 0,
    };
    _moves = count('moves');
    _fixes = count('fixes');
    _mistakes = count('mistakes');
    _noteCount = count('noteCount');
    _elapsedMs = count('elapsedMs');
    _conflicts = SudokuRules.conflicts(grid);
    // Kayıttaki "çözüldü" ızgaraya güvenmez: ızgara doğruysa çözülmüştür (gönderilmemişse yeniden gönderilir).
    _solved = _isSolution();
    if (_solved) {
      _durationMs = json['durationMs'] is int ? json['durationMs'] as int : _elapsedMs;
      _runningSince = null;
      if (json['threshold'] case final int t) _finishThreshold = _limits.clamp(t);
    }
    _selected = _solved ? null : _firstEmpty();
  }

  @override
  Map<String, dynamic> toJson() => {
    'v': 1,
    'entries': _entries,
    'notes': _notes,
    'moves': _moves,
    'fixes': _fixes,
    'mistakes': _mistakes,
    'noteCount': _noteCount,
    'elapsedMs': elapsed.inMilliseconds,
    'solved': _solved,
    'durationMs': ?_durationMs,
    'threshold': ?_finishThreshold,
  };

  @override
  GameFinish summary() => GameFinish(
    sessionId: 'sudoku-$day',
    durationMs: _durationMs ?? 0,
    moves: _moves,
    score: _fixes,
    success: success,
    summary: 'Mini Sudoku · ${_mmss(_durationMs ?? 0)}',
  );

  static String _mmss(int ms) {
    final s = ms ~/ 1000;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  int? _firstEmpty() {
    for (var i = 0; i < _cells; i++) {
      if (valueAt(i) == 0) return i;
    }
    return null;
  }

  bool _isSolution() {
    for (var i = 0; i < _cells; i++) {
      if (valueAt(i) != _puzzle.solution[i]) return false;
    }
    return true;
  }

  /// Kare seçer (ipucu karesi de seçilir: aynı rakamlar vurgulansın).
  void select(int i) {
    if (_solved || i < 0 || i >= _cells || _selected == i) return;
    _selected = i;
    notify();
  }

  /// Seçimi ok tuşlarıyla kaydırır (kenarda karşı kenara geçer).
  void moveSelection(int dRow, int dCol) {
    if (_solved) return;
    final s = _selected ?? 0;
    const n = SudokuRules.size;
    select(SudokuRules.indexOf((SudokuRules.rowOf(s) + dRow) % n, (SudokuRules.colOf(s) + dCol) % n));
  }

  void toggleNotesMode() {
    if (_solved) return;
    _notesMode = !_notesMode;
    notify();
  }

  /// Seçili kareye [digit] yazar; Not modunda boş karenin [digit] notunu açar / kapatır. İpucu karesinde yok sayılır.
  /// Rakam yazılınca karenin notları ve akranlarındaki aynı not silinir; rakam çakışıyorsa hatalı giriş sayılır. Izgara
  /// doğru dolarsa oyun biter.
  Future<void> input(int digit) async {
    final i = _selected;
    if (_solved || i == null || isGiven(i) || digit < 1 || digit > SudokuRules.size) return;
    final bit = 1 << (digit - 1);
    if (_notesMode) {
      if (_entries[i] != 0) return;
      if (_notes[i] & bit == 0) _noteCount++;
      _notes[i] ^= bit;
      notify();
      return save();
    }
    if (_entries[i] == digit) return;
    if (_entries[i] != 0) _fixes++;
    _entries[i] = digit;
    _moves++;
    _notes[i] = 0;
    for (final j in SudokuRules.peers[i]) {
      _notes[j] &= ~bit;
    }
    _conflicts = SudokuRules.conflicts(grid);
    if (_conflicts.contains(i)) _mistakes++;
    if (_isSolution()) {
      _durationMs = elapsed.inMilliseconds;
      _runningSince = null;
      _solved = true;
      _finishThreshold = _panelThreshold;
      _selected = null;
      _notesMode = false;
      notify();
      return complete();
    }
    notify();
    return save();
  }

  /// Seçili karedeki rakamı siler; rakam yoksa notları siler.
  Future<void> erase() async {
    final i = _selected;
    if (_solved || i == null || isGiven(i)) return;
    if (_entries[i] != 0) {
      _entries[i] = 0;
      _fixes++;
      _conflicts = SudokuRules.conflicts(grid);
    } else if (_notes[i] != 0) {
      _notes[i] = 0;
    } else {
      return;
    }
    notify();
    return save();
  }

  /// Ekran arka plana geçti: süre durur, kaydedilir.
  void pauseClock() {
    if (_solved || _runningSince == null) return;
    _elapsedMs = elapsed.inMilliseconds;
    _runningSince = null;
    unawaited(save());
  }

  /// Ekrana dönüldü: gün değiştiyse yeni bulmaca, değilse süre kaldığı yerden işler.
  void resumeClock() {
    checkDay();
    if (!_solved && _runningSince == null) {
      _runningSince = now;
      notify();
    }
  }

  @override
  void dispose() {
    pauseClock();
    super.dispose();
  }
}
