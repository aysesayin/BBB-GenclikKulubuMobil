import 'dart:async';
import 'dart:math' as math;

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/storage/cache_store.dart';
import '../../../data/models/games/game.dart';
import '../../../data/models/games/game_settings.dart';
import '../../../data/repositories/games_repository.dart';

/// "Hafıza Kartları" mini oyunu (yerleşik, Flame'siz). İstemci yalnız hamle
/// sayısı ve süreyi bildirir; BUAN sunucuda hesaplanır. Günlük değildir: istenildiği
/// kadar oynanır. En az hamleli oyun (rekor) cihazda [bestKey] altında saklanır. Puan (günde bir) için oyun en çok
/// [threshold] hamlede bitmeli ([goalMet]).
class MemoryGameViewModel extends BaseViewModel {
  MemoryGameViewModel(
    this._repo, {
    required this.gameId,
    this.pairs = 6,
    CacheStore? store,
    int? threshold,
    math.Random? random,
    DateTime Function()? clock,
    this.mismatchDelay = const Duration(milliseconds: 700),
  }) : _store = store,
       threshold = GameThreshold.defaults[GameIds.memory]!.clamp(threshold),
       _random = random ?? math.Random(),
       _clock = clock ?? DateTime.now {
    final saved = int.tryParse(store?.readString(bestKey) ?? '');
    _best = saved != null && saved > 0 ? saved : null;
    _deal();
  }

  /// En az hamle rekoru (sayı metni). `user.` önekli: oturum kapanınca silinir.
  static const bestKey = 'user.game.memory.best';

  final GamesRepository _repo;
  final CacheStore? _store;
  final String gameId;
  final int pairs;

  /// Puan hedefi: en çok kaç hamle (panelden).
  final int threshold;
  final math.Random _random;
  final DateTime Function() _clock;

  /// Eşleşmeyen iki kartın kapanmadan önce açık kaldığı süre.
  final Duration mismatchDelay;

  late List<int> _deck;
  final Set<int> _open = {};
  final Set<int> _matched = {};
  int? _first;
  bool _locked = false;
  int _moves = 0;
  DateTime? _startedAt;
  DateTime? _endedAt;
  bool _submitting = false;
  GameScoreResult? _result;
  bool _submitFailed = false;
  String _sessionId = '';
  int? _best;
  bool _newBest = false;
  int _round = 0;

  /// Kart → sembol indeksi (0..pairs-1).
  List<int> get deck => _deck;
  int get moves => _moves;
  bool get finished => _matched.length == _deck.length;

  /// Oyun puan hedefini tutturarak bitti.
  bool get goalMet => finished && _moves <= threshold;
  bool get submitting => _submitting;
  GameScoreResult? get result => _result;
  bool get submitFailed => _submitFailed;

  /// Kaçıncı dağıtım (her [restart]'ta artar): ekran kartları yeni dağıtımda baştan (kapalı) kurar.
  int get round => _round;

  /// İlk kart açıldı, süre işliyor (ya da oyun bitti).
  bool get started => _startedAt != null;

  /// Geçen süre: ilk karttan şimdiye; oyun bitince son eşleşmede durur.
  Duration get elapsed {
    final start = _startedAt;
    if (start == null) return Duration.zero;
    return (_endedAt ?? _clock()).difference(start);
  }

  /// En az hamleli bitiş (bu oyun dahil); hiç bitirilmediyse null.
  int? get best => _best;

  /// Bu oyun önceki rekoru geçti (ilk bitiş rekor sayılmaz).
  bool get isNewBest => _newBest;

  /// Bulunan çift sayısı (0..[pairs]).
  int get matchedPairs => _matched.length ~/ 2;

  bool isFaceUp(int i) => _open.contains(i) || _matched.contains(i);
  bool isMatched(int i) => _matched.contains(i);

  /// Eşleşmeyen çift kapanmayı bekliyor: bu kart o çiftten.
  bool isMismatched(int i) => _locked && _open.contains(i);

  void _deal() {
    _deck = [
      for (var s = 0; s < pairs; s++) ...[s, s],
    ]..shuffle(_random);
    _open.clear();
    _matched.clear();
    _first = null;
    _locked = false;
    _moves = 0;
    _startedAt = null;
    _endedAt = null;
    _result = null;
    _submitFailed = false;
    _newBest = false;
    _round++;
    _sessionId = 'mem-${_clock().microsecondsSinceEpoch}-${_random.nextInt(1000000)}';
  }

  void restart() {
    _deal();
    notify();
  }

  Future<void> flip(int i) async {
    if (_locked || finished || isFaceUp(i)) return;
    _startedAt ??= _clock();
    _open.add(i);
    final first = _first;
    if (first == null) {
      _first = i;
      notify();
      return;
    }
    _first = null;
    _moves++;
    if (_deck[first] == _deck[i]) {
      _open
        ..remove(first)
        ..remove(i);
      _matched.addAll([first, i]);
      if (finished) _endedAt = _clock();
      final record = finished && _takeBest();
      notify();
      if (finished) {
        // Rekor yazımı beklenmez: skor gönderimi (ve "Yükleniyor") hemen başlar.
        if (record) unawaited(_saveBest());
        await _submit();
      }
      return;
    }
    _locked = true;
    notify();
    await Future<void>.delayed(mismatchDelay);
    if (isDisposed) return;
    _open
      ..remove(first)
      ..remove(i);
    _locked = false;
    notify();
  }

  /// Hamle sayısı rekordan azsa (ya da ilk bitişse) rekoru günceller; kaydedilecekse true.
  bool _takeBest() {
    final previous = _best;
    if (previous != null && _moves >= previous) return false;
    _best = _moves;
    _newBest = previous != null;
    return true;
  }

  Future<void> _saveBest() async {
    try {
      await _store?.writeString(bestKey, '$_moves');
    } on Object {
      // Rekor yalnız cihazda; yazılamazsa skor gönderimi yine yapılır.
    }
  }

  Future<void> _submit() async {
    _submitting = true;
    _submitFailed = false;
    notify();
    final ms = _clock().difference(_startedAt ?? _clock()).inMilliseconds;
    final r = await _repo.finish(
      gameId,
      GameFinish(sessionId: _sessionId, durationMs: ms, moves: _moves, score: _moves, success: goalMet, summary: 'Hafıza Kartları · $_moves hamle'),
    );
    if (isDisposed) return;
    _submitting = false;
    switch (r) {
      case Success(:final data):
        _result = data;
      case Failure():
        _submitFailed = true;
    }
    notify();
  }

  Future<void> retrySubmit() async {
    if (finished && _result == null && !_submitting) await _submit();
  }
}
