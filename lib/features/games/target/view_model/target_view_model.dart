import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/utils/day_key.dart' show dayNumberOf;
import '../../../../data/models/games/game.dart';
import '../../view_model/daily_game_view_model.dart';
import '../data/target_puzzle.dart';

/// Sayıya dokunuşun sonucu (ekran titreşimi ve duyuruyu buna göre verir).
enum TargetTap { ignored, selected, deselected, combined, invalid, won }

/// Uygulanmış adım: [from] yuvasındaki sayı [into] yuvasındakiyle birleşti; [from] boşaldı, sonuç [into]'da.
@immutable
class TargetMove {
  const TargetMove({required this.from, required this.into, required this.step});

  final int from, into;
  final TargetStep step;
}

/// Hedef Sayı: günün 6 sayısını dört işlemle birleştirip hedefe ulaş. Sayıya, işleme, sonra ikinci sayıya dokununca
/// iki sayı kaybolur, sonuç ikincinin yerine gelir (ve seçili kalır, zincir kurulabilsin). Kural dışı işlem yapılmaz,
/// nedeni [error]'da. Geri al / Baştan; hedef tahtada belirince kazanılır; "Pes et" günü kaybederek bitirir. Herkese
/// aynı gün aynı bulmaca; ilerleme günlük kaydedilir, biten gün yeniden oynanmaz.
class TargetViewModel extends DailyGameViewModel {
  TargetViewModel(super.repo, super.store, {super.clock, TargetPuzzle Function(int dayNumber)? puzzleOf})
    : _puzzleOf = puzzleOf ?? TargetPuzzle.ofDay,
      super(gameId: GameIds.target, storagePrefix: storagePrefixValue) {
    startDay();
  }

  static const storagePrefixValue = 'user.game.target.';

  final TargetPuzzle Function(int dayNumber) _puzzleOf;

  late TargetPuzzle _puzzle;
  List<int?> _slots = const [];
  final List<TargetMove> _moves = [];
  int? _selected;
  TargetOp? _op;
  TargetRule? _error;
  int _invalidCount = 0;
  bool _gaveUp = false;
  int _closest = 0;
  DateTime? _startedAt;
  int? _durationMs;
  Future<void>? _pending;

  TargetPuzzle get puzzle => _puzzle;
  int get target => _puzzle.target;

  /// Altı yuva (2×3 ızgara); birleşince boşalan yuva null.
  List<int?> get slots => List.unmodifiable(_slots);
  int? get selected => _selected;
  TargetOp? get op => _op;

  /// Son kural dışı denemenin nedeni (bir sonraki dokunuşta silinir).
  TargetRule? get error => _error;

  /// Her kural dışı denemede artar (ekran sallanır).
  int get invalidCount => _invalidCount;
  List<TargetStep> get steps => [for (final m in _moves) m.step];

  /// Oyuncunun işlemle kurduğu sayıların yuvaları (ızgarada ayrı zemin).
  Set<int> get madeSlots {
    final made = <int>{};
    for (final m in _moves) {
      made
        ..remove(m.from)
        ..add(m.into);
    }
    return made;
  }

  /// Son adımın sonucunun yuvası (yeni karo belirerek gelir).
  int? get lastInto => _moves.isEmpty ? null : _moves.last.into;
  bool get canUndo => !finished && _moves.isNotEmpty;
  bool get won => _slots.contains(target);
  bool get gaveUp => _gaveUp;

  @override
  bool get finished => won || _gaveUp;

  /// Tahtada şu an hedefe en yakın sayı (eşitlikte küçüğü).
  int get nearest => _nearestOf(_slots.whereType<int>());

  /// Gün boyunca ulaşılan en yakın sayı (geri alınan adımlar dahil). Kaybedilen günün sonucu.
  int get closest => _closest;
  Duration get elapsed => Duration(milliseconds: _durationMs ?? 0);

  /// Arka planda süren kayıt / gönderim (testler bekler).
  @visibleForTesting
  Future<void> get pending => _pending ?? Future<void>.value();

  int _nearestOf(Iterable<int> xs) {
    int? best;
    for (final x in xs) {
      if (best == null || _better(x, best)) best = x;
    }
    return best ?? 0;
  }

  bool _better(int x, int than) {
    final dx = (x - target).abs();
    final dt = (than - target).abs();
    return dx < dt || (dx == dt && x < than);
  }

  @override
  void resetDay() {
    _puzzle = _puzzleOf(dayNumberOf(now));
    _slots = [..._puzzle.numbers];
    _moves.clear();
    _selected = null;
    _op = null;
    _error = null;
    _invalidCount = 0;
    _gaveUp = false;
    _closest = _nearestOf(_puzzle.numbers);
    _startedAt = now;
    _durationMs = null;
  }

  @override
  void restore(Map<String, dynamic> json) {
    // Adımlar bulmacanın üstünde yeniden oynanır; bozuk adımda durulur (gerisi yok sayılır).
    if (json['moves'] case final List<dynamic> moves) {
      for (final m in moves) {
        if (m is! List || m.length != 3) break;
        final [from, opIndex, into] = m;
        if (from is! int || opIndex is! int || into is! int || opIndex < 0 || opIndex >= TargetOp.values.length) break;
        if (!_apply(from, TargetOp.values[opIndex], into)) break;
      }
    }
    if (json['closest'] case final int c when c > 0 && _better(c, _closest)) _closest = c;
    _gaveUp = json['gaveUp'] == true;
    if (json['startedAt'] case final int s) _startedAt = DateTime.fromMillisecondsSinceEpoch(s);
    if (json['durationMs'] case final int d) _durationMs = d;
    if (finished) _selected = null;
  }

  @override
  Map<String, dynamic> toJson() => {
    'v': 1,
    'moves': [
      for (final m in _moves) [m.from, m.step.op.index, m.into],
    ],
    'closest': _closest,
    'gaveUp': _gaveUp,
    if (_startedAt case final s?) 'startedAt': s.millisecondsSinceEpoch,
    'durationMs': ?_durationMs,
  };

  @override
  GameFinish summary() => GameFinish(
    sessionId: 'target-$day',
    durationMs: _durationMs ?? 0,
    moves: _moves.length,
    score: won ? _moves.length : 0,
    success: won,
    summary: won ? 'Hedef Sayı · $target · ${_moves.length} adım' : 'Hedef Sayı · $target · en yakın $_closest',
  );

  /// Yuvaları birleştirir; geçersizse hiçbir şey değişmez ve false.
  bool _apply(int from, TargetOp op, int into) {
    if (from == into || !_valid(from) || !_valid(into)) return false;
    final a = _slots[from];
    final b = _slots[into];
    if (a == null || b == null) return false;
    final r = op.apply(a, b);
    if (r == null) return false;
    _slots[from] = null;
    _slots[into] = r;
    _moves.add(TargetMove(from: from, into: into, step: TargetStep(a, op, b, r)));
    if (_better(r, _closest)) _closest = r;
    return true;
  }

  bool _valid(int slot) => slot >= 0 && slot < _slots.length;

  /// Sayıya dokunuş: seçer / seçimi kaldırır / seçimi değiştirir; işlem seçiliyse ikinci sayıyla birleştirir.
  TargetTap tapNumber(int slot) {
    if (finished || !_valid(slot) || _slots[slot] == null) return TargetTap.ignored;
    _error = null;
    final first = _selected;
    final op = _op;
    if (first == slot) {
      _selected = null;
      _op = null;
      notify();
      return TargetTap.deselected;
    }
    if (first == null || op == null) {
      _selected = slot;
      notify();
      return TargetTap.selected;
    }
    final why = op.whyInvalid(_slots[first]!, _slots[slot]!);
    if (why != null) {
      _error = why;
      _invalidCount++;
      notify();
      return TargetTap.invalid;
    }
    _apply(first, op, slot);
    _op = null;
    final win = won;
    _selected = win ? null : slot;
    if (win) _durationMs = now.difference(_startedAt ?? now).inMilliseconds;
    notify();
    _pending = win ? complete() : save();
    return win ? TargetTap.won : TargetTap.combined;
  }

  /// İşlem seçer (aynısına yeniden dokunmak bırakır). Önce bir sayı seçilmiş olmalı.
  bool chooseOp(TargetOp op) {
    if (finished || _selected == null) return false;
    _error = null;
    _op = _op == op ? null : op;
    notify();
    return true;
  }

  /// Son adımı geri alır: iki sayı yerine döner, seçim kalkar.
  void undo() {
    if (!canUndo) return;
    final m = _moves.removeLast();
    _slots[m.from] = m.step.a;
    _slots[m.into] = m.step.b;
    _clearSelection();
    _pending = save();
  }

  /// Bütün adımları geri alır (süre sürer).
  void restart() {
    if (!canUndo) return;
    _moves.clear();
    _slots = [..._puzzle.numbers];
    _clearSelection();
    _pending = save();
  }

  void _clearSelection() {
    _selected = null;
    _op = null;
    _error = null;
    notify();
  }

  /// Pes et: gün kaybedilerek biter, en yakın sayı ve günün çözümü gösterilir.
  Future<void> giveUp() {
    if (finished) return pending;
    _gaveUp = true;
    _selected = null;
    _op = null;
    _error = null;
    _durationMs = now.difference(_startedAt ?? now).inMilliseconds;
    notify();
    return _pending = complete();
  }

  /// Gün değişince yarım kalan kayıt beklenmez (yeni günün durumu kurulur).
  @override
  void checkDay() {
    final before = day;
    super.checkDay();
    if (day != before) _pending = null;
  }
}
