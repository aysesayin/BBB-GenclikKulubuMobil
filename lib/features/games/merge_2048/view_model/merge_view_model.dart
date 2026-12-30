import 'dart:async';
import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/utils/day_key.dart' show dayKeyOf;
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../data/game_records.dart';
import '../../view_model/game_reward_mixin.dart';
import '../data/merge_board.dart';

/// 2048'in aşaması: oyun → (2048 yapılınca) kazandın → istenirse devam → hamle kalmayınca bitti.
enum MergePhase { playing, won, over }

/// Yapılan hamle: kazanılan puan ve gelen yeni karo (ekran okuyucu duyurusu için).
typedef MergeMove = ({int gained, MergeTile? spawned});

/// 2048: sınırsız. Süren oyun cihazda saklanır, sayfaya dönünce kaldığı yerden sürer. En iyi puan [GameRecords]'ta: oyun
/// bitince, 2048 yapılınca ve ekran kapanırken yazılır.
///
/// Puan (günde bir) [threshold] karosu yapıldığı anda istenir, oyunun bitmesi beklenmez. Dünden kalan tahtada karo zaten
/// duruyorsa ([goalPassed]) o oyundan bir daha istenmez: yeni oyun gerekir. Gönderilemeyen puan oyunla saklanır, aynı gün
/// oyun yeniden açılınca kendiliğinden gönderilir.
class MergeViewModel extends BaseViewModel with GameRewardMixin {
  MergeViewModel({
    CacheStore? store,
    GameRecords? records,
    GamesRepository? repository,
    int? threshold,
    DateTime Function()? clock,
    math.Random? random,
    this.resultDelay = const Duration(milliseconds: 900),
  }) : _store = store ?? sl<CacheStore>(),
       _records = records ?? sl<GameRecords>(),
       rewardRepository = repository ?? gamesRepositoryOrNull(),
       threshold = GameThreshold.defaults[GameIds.merge2048]!.clamp(threshold),
       _clock = clock ?? DateTime.now,
       _random = random ?? math.Random() {
    if (!_restore()) _begin();
    if (_unsent != null) unawaited(_sendReward());
  }

  static const storeKey = 'user.game.merge2048';

  /// Son hamle tahtada görülsün diye sonuç ekranı bu kadar sonra gelir.
  final Duration resultDelay;

  final CacheStore _store;
  final GameRecords _records;
  final math.Random _random;
  final DateTime Function() _clock;

  @override
  final GamesRepository? rewardRepository;

  @override
  String get rewardGameId => GameIds.merge2048;

  /// Puan hedefi: en az hangi karo (panelden).
  final int threshold;

  /// Puanı istenmiş ama yanıtı gelmemiş oyunun oturum kimliği; [_unsentDay] hedefin geçildiği gün.
  String? _unsent, _unsentDay;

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

  /// Puan hedefinin karosu tahtada: bu oyundan bir daha puan istenmez.
  bool get goalPassed => _board.highest >= threshold;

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
    final passed = goalPassed;
    final gained = _board.slide(direction);
    if (gained == null) {
      _stuck++;
      notify();
      return null;
    }
    final spawned = _board.spawn();
    if (!passed && goalPassed) {
      _unsent = '2048-${_clock().microsecondsSinceEpoch}';
      _unsentDay = dayKeyOf(_clock());
      unawaited(_sendReward());
    }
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

  /// Puanı ister; yanıt gelince (puan, "zaten alındı", "giriş yap") saklanan istek düşer.
  Future<void> _sendReward() async {
    final session = _unsent;
    if (session == null) return;
    await sendReward(
      GameFinish(sessionId: session, durationMs: 0, score: score, summary: '2048 · $threshold karosu'),
    );
    // Misafirde istek saklanır: giriş yapınca aynı gün oyun açılınca gönderilir.
    if (isDisposed || session != _unsent || (result?.signInRequired ?? true)) return;
    _unsent = _unsentDay = null;
    if (_phase == MergePhase.playing && !settling) _save();
  }

  @override
  Future<void> retrySubmit() => submitting ? Future.value() : _sendReward();

  void _begin() {
    _unsent = _unsentDay = null;
    clearReward();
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
          'reward': ?_unsent,
          if (_unsent != null) 'rewardDay': _unsentDay,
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
    // Yalnız aynı gün: dünün hedefi bugünün puanı sayılmaz.
    if (j['reward'] case final String session when j['rewardDay'] == dayKeyOf(_clock())) {
      _unsent = session;
      _unsentDay = dayKeyOf(_clock());
    }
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
