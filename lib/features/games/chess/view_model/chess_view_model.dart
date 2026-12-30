import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../data/game_records.dart';
import '../../view_model/game_reward_mixin.dart';
import '../data/chess_board.dart';
import '../data/chess_engine.dart';
import '../data/chess_game.dart';

/// Rakip: telefon ya da aynı telefondaki ikinci kişi.
enum ChessMode { phone, twoPlayers }

/// Telefona karşı oynarken kişinin taşları.
enum ChessSide { white, black, random }

/// Başlangıç (rakip seçimi) → oyun → sonuç.
enum ChessPhase { setup, playing, finished }

/// Kareye dokunuşun sonucu.
enum ChessTap {
  /// Taş seçildi, hamleleri işaretlendi.
  selected,

  /// Seçim kalktı.
  cleared,
  moved,

  /// Piyon son sıraya ulaşıyor: ne olacağı sorulur ([ChessViewModel.promote]).
  promotion,

  /// Sıra kişide değil ya da boş kare.
  ignored,
}

/// Telefonun hamlesi (UCI); testte sahtesi verilir.
typedef ChessEngine = Future<String?> Function(ChessEngineRequest request);

/// Arama arayüzü dondurmasın diye ayrı isolate'te çalışır.
Future<String?> _isolateEngine(ChessEngineRequest request) => compute(pickChessMove, request);

/// Satranç: telefona karşı üç düzeyde ya da aynı telefonda iki kişi. Sınırsız. Süren oyun cihazda saklanır.
/// Telefona karşı galibiyet sayısı ve oyun sayısı [GameRecords]'ta (`best` = galibiyet). Puan (günde bir) telefonu yenince
/// gelir, her düzeyde; iki kişilik oyunda yok.
class ChessViewModel extends BaseViewModel with GameRewardMixin {
  ChessViewModel({
    CacheStore? store,
    GameRecords? records,
    GamesRepository? repository,
    ChessEngine? engine,
    math.Random? random,
    this.thinkTime = const Duration(milliseconds: 600),
    this.resultDelay = const Duration(milliseconds: 1400),
  }) : _store = store ?? sl<CacheStore>(),
       _records = records ?? sl<GameRecords>(),
       rewardRepository = repository ?? gamesRepositoryOrNull(),
       _engine = engine ?? _isolateEngine,
       _random = random ?? math.Random() {
    _restore();
  }

  static const storeKey = 'user.game.chess';

  /// Telefon en az bu kadar "düşünür": hamlesi birden belirmesin.
  final Duration thinkTime;

  /// Son hamle tahtada görülsün diye sonuç ekranı bu kadar sonra gelir.
  final Duration resultDelay;

  final CacheStore _store;
  final GameRecords _records;

  @override
  final GamesRepository? rewardRepository;

  @override
  String get rewardGameId => GameIds.chess;

  final ChessEngine _engine;
  final math.Random _random;

  ChessPhase _phase = ChessPhase.setup;
  ChessMode _mode = ChessMode.phone;
  ChessLevel _level = ChessLevel.easy;
  ChessSide _side = ChessSide.white;
  bool _humanWhite = true;
  bool _flipped = false;
  ChessGame _game = ChessGame();
  int? _selected;
  (int, int)? _promoting;

  bool _thinking = false;

  /// Her hamle isteği ve geri alma artırır: geciken eski yanıt oynanmaz.
  int _ticket = 0;
  Timer? _thinkTimer, _resultTimer;

  ChessPhase get phase => _phase;
  ChessMode get mode => _mode;
  ChessLevel get level => _level;
  ChessSide get side => _side;
  ChessGame get game => _game;
  bool get thinking => _thinking;

  /// Seçili kare; yoksa null.
  int? get selected => _selected;

  /// Siyah altta mı?
  bool get flipped => _flipped;

  /// Telefona karşı kişinin rengi; iki kişide anlamsız.
  bool get humanWhite => _humanWhite;

  GameRecord? get record => _records.of(GameIds.chess);

  /// Dokunuş hamle yapabilir: oyun sürüyor, telefon düşünmüyor, sıra kişide.
  bool get canPlay =>
      _phase == ChessPhase.playing && _game.outcome == null && !_thinking && _isHuman(_game.whiteToMove);

  bool _isHuman(bool white) => _mode == ChessMode.twoPlayers || white == _humanWhite;

  /// Oyunda oynanan tam hamle sayısı (beyaz + siyah = 1).
  int get moveCount => (_game.moves.length + 1) ~/ 2;

  /// Telefona karşı kişi kazandı mı; berabere, süren oyun ya da iki kişide null.
  bool? get humanWon => switch (_game.whiteWon) {
    final white? when _mode == ChessMode.phone => white == _humanWhite,
    _ => null,
  };

  /// Şah altındaki şahın karesi.
  int? get checkedKing => _game.inCheck ? _game.board.kingOf(white: _game.whiteToMove) : null;

  /// Seçili taşın gidebileceği kareler.
  Set<int> get targets => switch (_selected) {
    final from? => {for (final m in _game.movesFrom(from)) m.to},
    _ => const {},
  };

  // ── Başlangıç ─────────────────────────────────────────────────────────────────────────────────────────────────

  void selectMode(ChessMode value) => _choose(() => _mode = value);
  void selectLevel(ChessLevel value) => _choose(() => _level = value);
  void selectSide(ChessSide value) => _choose(() => _side = value);

  void _choose(VoidCallback set) {
    if (_phase != ChessPhase.setup) return;
    set();
    _save();
    notify();
  }

  /// Seçilen rakiple yeni oyun ("Başla", "Tekrar oyna").
  void start() {
    _cancelTimers();
    clearReward();
    _game = ChessGame();
    _selected = null;
    _promoting = null;
    _humanWhite = switch (_side) {
      ChessSide.white => true,
      ChessSide.black => false,
      ChessSide.random => _random.nextBool(),
    };
    _flipped = _mode == ChessMode.phone && !_humanWhite;
    _phase = ChessPhase.playing;
    _save();
    notify();
    _replyIfNeeded();
  }

  /// Süren ya da biten oyunu bırakıp rakip seçimine döner.
  void newGame() {
    _cancelTimers();
    clearReward();
    _game = ChessGame();
    _selected = null;
    _promoting = null;
    _phase = ChessPhase.setup;
    _save();
    notify();
  }

  // ── Oyun ──────────────────────────────────────────────────────────────────────────────────────────────────────

  /// Kareye dokunuş: kendi taşı seçer, işaretli kareye oynar, başka kare seçimi kaldırır.
  ChessTap tap(int square) {
    if (!canPlay) return ChessTap.ignored;
    final from = _selected;
    if (from != null) {
      final moves = _game.movesFrom(from).where((m) => m.to == square);
      if (moves.length > 1) {
        _promoting = (from, square);
        return ChessTap.promotion;
      }
      if (moves.isNotEmpty) {
        _play(moves.first);
        return ChessTap.moved;
      }
    }
    final piece = _game.board[square];
    final own = piece != 0 && (piece > 0) == _game.whiteToMove;
    if (own && square != from) {
      _selected = square;
      notify();
      return ChessTap.selected;
    }
    if (from == null) return ChessTap.ignored;
    _selected = null;
    notify();
    return ChessTap.cleared;
  }

  /// [ChessTap.promotion] sonrası seçilen taş; null → vazgeçildi, piyon yerinde kalır.
  bool promote(ChessPiece? piece) {
    final waiting = _promoting;
    _promoting = null;
    if (waiting == null || piece == null || !canPlay) return false;
    final (from, to) = waiting;
    final move = _game.movesFrom(from).where((m) => m.to == to && m.promotion == piece).firstOrNull;
    if (move == null) return false;
    _play(move);
    return true;
  }

  void _play(ChessMove move) {
    if (!_game.play(move)) return;
    _selected = null;
    if (_game.outcome != null) {
      _finish();
    } else {
      _save();
    }
    notify();
    _replyIfNeeded();
  }

  /// Geri alınacak hamle var mı: iki kişide herhangi bir hamle, telefona karşı kişinin kendi hamlesi.
  bool get canUndo =>
      _phase == ChessPhase.playing &&
      _game.outcome == null &&
      _game.moves.length > (_mode == ChessMode.phone && !_humanWhite ? 1 : 0);

  /// İki kişide son hamleyi, telefona karşı kişinin son hamlesini (ve telefonun yanıtını) geri alır.
  bool undo() {
    if (!canUndo) return false;
    _stopThinking();
    _selected = null;
    do {
      _game.undo();
    } while (!_isHuman(_game.whiteToMove));
    _save();
    notify();
    return true;
  }

  void flip() {
    _flipped = !_flipped;
    _save();
    notify();
  }

  // ── Telefonun hamlesi ─────────────────────────────────────────────────────────────────────────────────────────

  void _replyIfNeeded() {
    if (_phase == ChessPhase.playing && _game.outcome == null && !_isHuman(_game.whiteToMove)) unawaited(_think());
  }

  Future<void> _think() async {
    final ticket = ++_ticket;
    final clock = Stopwatch()..start();
    _thinking = true;
    notify();
    String? reply;
    try {
      reply = await _engine(
        ChessEngineRequest(
          fen: _game.board.fen,
          level: _level,
          seed: _random.nextInt(1 << 30),
          positionCounts: _game.positionCounts,
        ),
      );
    } on Object {
      // Arama başlatılamadı: aşağıda kurala uygun bir hamle seçilir, oyun takılmaz.
    }
    if (isDisposed || ticket != _ticket) return;
    final wait = thinkTime - clock.elapsed;
    _thinkTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (ticket != _ticket) return;
      _thinking = false;
      final legal = _game.legalMoves;
      _play(legal.where((m) => m.uci == reply).firstOrNull ?? legal[_random.nextInt(legal.length)]);
    });
  }

  void _stopThinking() {
    _ticket++;
    _thinkTimer?.cancel();
    _thinking = false;
  }

  void _cancelTimers() {
    _stopThinking();
    _resultTimer?.cancel();
  }

  // ── Bitiş ve kayıt ────────────────────────────────────────────────────────────────────────────────────────────

  void _finish() {
    if (_mode == ChessMode.phone) unawaited(_submit());
    if (humanWon ?? false) {
      unawaited(
        sendReward(
          GameFinish(
            sessionId: 'chess-${DateTime.now().microsecondsSinceEpoch}',
            durationMs: 0,
            moves: moveCount,
            score: 1,
            summary: 'Satranç · $moveCount hamlede galibiyet',
          ),
        ),
      );
    }
    _save(moves: false);
    _resultTimer = Timer(resultDelay, () {
      _phase = ChessPhase.finished;
      notify();
    });
  }

  Future<void> _submit() async {
    final won = humanWon ?? false;
    try {
      await _records.submit(GameIds.chess, (record?.best ?? 0) + (won ? 1 : 0));
      notify();
    } on Object {
      // Depo yazılamadı: sonuç yine gösterilir, sayı artmaz.
    }
  }

  /// Seçimler hep saklanır; [moves] false ya da başlangıç ekranında oyun saklanmaz.
  void _save({bool moves = true}) => unawaited(
    _store
        .writeJson(storeKey, {
          'mode': _mode.name,
          'level': _level.name,
          'side': _side.name,
          'white': _humanWhite,
          'flipped': _flipped,
          if (moves && _phase == ChessPhase.playing) 'moves': [for (final m in _game.moves) m.uci],
        })
        .then<void>((_) {}, onError: (Object _) {}),
  );

  /// Son seçimler ve varsa süren oyun. Hamleler baştan oynanır: geri alma ve tekrar sayımı da geri gelir.
  void _restore() {
    final j = _store.readJson(storeKey);
    if (j == null) return;
    _mode = ChessMode.values.where((v) => v.name == j['mode']).firstOrNull ?? _mode;
    _level = ChessLevel.byName(j['level']);
    _side = ChessSide.values.where((v) => v.name == j['side']).firstOrNull ?? _side;
    final moves = j['moves'];
    if (moves is! List || moves.isEmpty) return;
    final game = ChessGame();
    if (!moves.every((m) => game.playUci('$m')) || game.outcome != null) return;
    _game = game;
    _humanWhite = j['white'] != false;
    _flipped = j['flipped'] == true;
    _phase = ChessPhase.playing;
    _replyIfNeeded();
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }
}
