import 'dart:async';
import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../data/models/games/game.dart';
import '../../data/game_records.dart';
import '../data/merge_board.dart';

/// 2048'in aşaması: oyun → (2048 yapılınca) kazandın → istenirse devam → hamle kalmayınca bitti.
enum MergePhase { playing, won, over }

/// Yapılan hamle: kazanılan puan ve gelen yeni karo (ekran okuyucu duyurusu için).
typedef MergeMove = ({int gained, MergeTile? spawned});

/// 2048: sınırsız, BU'AN puansız. Süren oyun cihazda saklanır, sayfaya dönünce kaldığı yerden sürer. En iyi puan
/// [GameRecords]'ta: oyun bitince, 2048 yapılınca ve ekran kapanırken yazılır.
class MergeViewModel extends BaseViewModel {
  MergeViewModel({
    CacheStore? store,
    GameRecords? records,
    math.Random? random,
    this.resultDelay = const Duration(milliseconds: 900),
  }) : _store = store ?? sl<CacheStore>(),
       _records = records ?? sl<GameRecords>(),
       _random = random ?? math.Random() {
    if (!_restore()) _begin();
  }

  static const storeKey = 'user.game.merge2048';

  /// Son hamle tahtada görülsün diye sonuç ekranı bu kadar sonra gelir.
  final Duration resultDelay;

  final CacheStore _store;
  final GameRecords _records;
  final math.Random _random;

  late MergeBoard _board;
  MergePhase _phase = MergePhase.playing;

  /// 2048 yapıldı (kazandın ekranı bir kez gelir).
  bool _reachedGoal = false;

  /// Bu oyun oynama sayısına eklendi (2048'de; sonradan bitince yeniden sayılmaz).
  bool _counted = false;

  /// Oyun başlarkenki rekor; hiç yoksa null.
  int? _bestBefore;

  int _stuck = 0;
  Timer? _resultTimer;

  MergeBoard get board => _board;
  MergePhase get phase => _phase;
  int get score => _board.score;
  bool get reachedGoal => _reachedGoal;

  /// Sonuç ekranı bekleniyor: hamle alınmaz.
  bool get settling => _resultTimer != null;

  int get best => math.max(_records.of(GameIds.merge2048)?.best ?? 0, score);

  /// Bu oyun, başladığındaki rekoru geçti (ilk oyun da rekordur).
  bool get newRecord => score > (_bestBefore ?? 0);

  /// Hiçbir karonun oynamadığı deneme sayısı: tahta sallanır.
  int get stuck => _stuck;

  /// 2048'den sonra oynanacak hamle var mı ("Devam et").
  bool get canKeepGoing => _phase == MergePhase.won && _board.canMove;

  /// Karoları kaydırır; hiçbiri oynamadıysa ya da oyun sürmüyorsa null.
  MergeMove? move(MergeDirection direction) {
    if (_phase != MergePhase.playing || settling) return null;
    final gained = _board.slide(direction);
    if (gained == null) {
      _stuck++;
      notify();
      return null;
    }
    final spawned = _board.spawn();
    if (!_reachedGoal && _board.highest >= MergeBoard.goal) {
      _reachedGoal = true;
      _end(MergePhase.won);
    } else if (!_board.canMove) {
      _end(MergePhase.over);
    } else {
      _save();
    }
    notify();
    return (gained: gained, spawned: spawned);
  }

  void _end(MergePhase phase) {
    unawaited(_submit(finished: !_counted));
    _counted = true;
    if (phase == MergePhase.over) {
      unawaited(_store.remove(storeKey));
    } else {
      _save(phase: phase);
    }
    _resultTimer = Timer(resultDelay, () {
      _resultTimer = null;
      _phase = phase;
      notify();
    });
  }

  /// 2048'den sonra aynı tahtayla devam.
  void keepGoing() {
    if (!canKeepGoing) return;
    _phase = MergePhase.playing;
    _save();
    notify();
  }

  /// Yeni oyun; süren oyunun puanı rekorsa kaybolmaz.
  void restart() {
    saveBest();
    _resultTimer?.cancel();
    _resultTimer = null;
    _begin();
    notify();
  }

  /// Süren oyunun puanı rekoru geçtiyse yazar (ekran kapanırken, uygulama arka plana geçerken).
  void saveBest() {
    if (score > (_records.of(GameIds.merge2048)?.best ?? 0)) unawaited(_submit(finished: false));
  }

  Future<void> _submit({required bool finished}) async {
    try {
      await _records.submit(GameIds.merge2048, score, finished: finished);
    } on Object {
      // Depo yazılamadı: oyun sürer, rekor sayılmaz.
    }
  }

  void _begin() {
    _board = MergeBoard(random: _random)..start();
    _phase = MergePhase.playing;
    _reachedGoal = false;
    _counted = false;
    _stuck = 0;
    _bestBefore = _records.of(GameIds.merge2048)?.best;
    _save();
  }

  void _save({MergePhase? phase}) => unawaited(
    _store
        .writeJson(storeKey, {
          'cells': _board.cells,
          'score': _board.score,
          'won': (phase ?? _phase) == MergePhase.won,
          'goal': _reachedGoal,
          'counted': _counted,
          'best': _bestBefore,
        })
        .then<void>((_) {}, onError: (Object _) {}),
  );

  /// Kayıttaki oyun; yoksa ya da bozuksa false (yeni oyun başlar).
  bool _restore() {
    final j = _store.readJson(storeKey);
    final cells = j?['cells'], score = j?['score'];
    if (j == null || cells is! List || cells.length != MergeBoard.cellCount || score is! int) return false;
    final values = [for (final v in cells) v is int ? v : -1];
    // Karolar 2'nin kuvvetidir.
    if (values.any((v) => v < 0 || v == 1 || v & (v - 1) != 0) || values.every((v) => v == 0)) return false;
    _board = MergeBoard.of(values, score: score, random: _random);
    _reachedGoal = j['goal'] == true;
    _counted = j['counted'] == true;
    _bestBefore = j['best'] is int ? j['best'] as int : null;
    _phase = j['won'] == true ? MergePhase.won : MergePhase.playing;
    return _phase == MergePhase.won || _board.canMove;
  }

  @override
  void dispose() {
    _resultTimer?.cancel();
    saveBest();
    super.dispose();
  }
}
