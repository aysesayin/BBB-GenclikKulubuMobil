import 'dart:async';
import 'dart:math' as math;

import '../../../../core/utils/day_key.dart' show dayNumberOf;
import '../../../../data/models/games/game.dart';
import '../../view_model/daily_game_view_model.dart';
import '../data/puzzle_scenes.dart';

/// Bursa Yapbozu: günün fotoğrafı n×n karışık parçada (Normal 4×4, Kolay Mod 3×3). İki parçaya sırayla dokununca
/// ya da biri ötekinin üstüne sürüklenince yer değiştirirler; doğru yerine gelen parça oturur, bir daha kımıldamaz.
/// Herkese aynı gün aynı fotoğraf ve aynı karışık başlangıç.
class PuzzleViewModel extends DailyGameViewModel {
  PuzzleViewModel(super.repo, super.store, {int size = normalSize, super.clock})
    : _preferredSize = math.max(2, size),
      super(gameId: GameIds.puzzle, storagePrefix: storagePrefixValue) {
    startDay();
  }

  static const storagePrefixValue = 'user.game.puzzle.';
  static const normalSize = 4;
  static const easySize = 3;

  final int _preferredSize;

  int _size = normalSize;
  List<int> _order = const [];
  int? _selected;
  int _moves = 0;
  DateTime? _startedAt;
  int? _durationMs;

  PuzzlePhoto? _photo;
  List<PuzzlePhoto> _candidates = const [];
  bool _photoLocked = false;
  bool _loadingPhoto = false;
  bool _photoError = false;
  int _photoAttempt = 0;
  PuzzleScene _scene = PuzzleScene.mountain;

  /// Kenardaki parça sayısı (n).
  int get size => _size;
  int get pieceCount => _size * _size;

  /// Konum → o konumdaki parça.
  List<int> get order => List.unmodifiable(_order);

  /// [position] konumundaki parça.
  int pieceAt(int position) => _order[position];
  int? get selected => _selected;
  int get moves => _moves;
  int get durationMs => _durationMs ?? 0;

  /// Oyun sürerken gösterilen süre: ilk hamleden şimdiye (hamle yoksa 0); çözülünce gönderilen süre.
  Duration get elapsed {
    if (_durationMs case final d?) return Duration(milliseconds: d);
    final start = _startedAt;
    return start == null ? Duration.zero : now.difference(start);
  }

  /// Süre işliyor mu (ilk hamle yapıldı, resim henüz tamamlanmadı).
  bool get timing => _startedAt != null && !finished;

  /// Günün fotoğrafı; null → [scene] çizimi.
  PuzzlePhoto? get photo => _photo;
  PuzzleScene get scene => _scene;

  /// Fotoğraf listesi bekleniyor (parçalar daha oynanmaz).
  bool get loadingPhoto => _loadingPhoto;

  /// Başlanmış oyunun fotoğrafı yüklenemedi (resim oyun ortasında değişmez): ekran "Tekrar dene" gösterir.
  bool get photoError => _photoError;

  /// Her yeniden denemede artar: ekran fotoğrafı baştan yükler.
  int get photoAttempt => _photoAttempt;

  bool _valid(int position) => position >= 0 && position < _order.length;
  bool isPlaced(int position) => _valid(position) && _order[position] == position;
  int get placedCount => [for (var i = 0; i < _order.length; i++) if (_order[i] == i) i].length;
  bool get solved => _order.isNotEmpty && placedCount == _order.length;

  @override
  bool get finished => solved;

  /// Parçalar oynanabilir mi (resim hazır, oyun bitmedi).
  bool get _playable => !finished && !_loadingPhoto && !_photoError;

  @override
  void resetDay() {
    final n = dayNumberOf(now);
    _size = _preferredSize;
    _order = shuffled(n, _size);
    _selected = null;
    _moves = 0;
    _startedAt = null;
    _durationMs = null;
    _photo = null;
    _candidates = const [];
    _photoLocked = false;
    _loadingPhoto = false;
    _photoError = false;
    _scene = PuzzleScene.ofDay(n);
  }

  /// Gün tohumlu karıştırma; başta hiçbir parça yerinde değil. [size] en az 2.
  static List<int> shuffled(int seed, int size) {
    final rnd = math.Random(seed * 97 + size);
    final list = List<int>.generate(size * size, (i) => i);
    do {
      list.shuffle(rnd);
    } while ([for (var i = 0; i < list.length; i++) if (list[i] == i) i].isNotEmpty);
    return list;
  }

  @override
  void restore(Map<String, dynamic> json) {
    final size = json['size'];
    final order = json['order'];
    // Bozuk kayıt yok sayılır (gün baştan). Başlanmış oyun, başladığı boyutla sürer (Kolay Mod arada değişse bile).
    if (size is! int || size < 2 || order is! List || order.length != size * size) return;
    final list = [for (final o in order) if (o is int) o];
    if (list.length != order.length || list.toSet().length != list.length || !list.every((o) => o >= 0 && o < list.length)) return;
    _size = size;
    _order = list;
    if (json['moves'] case final int m when m >= 0) _moves = m;
    if (json['startedAt'] case final int s) _startedAt = DateTime.fromMillisecondsSinceEpoch(s);
    if (json['durationMs'] case final int d) _durationMs = d;
    if (json['photo'] case {'id': final String id, 'title': final String title, 'url': final String url}) {
      _photo = PuzzlePhoto(id: id, title: title, imageUrl: url);
      _photoLocked = true;
    } else if (_moves > 0) {
      // Çizimle başlanmış gün çizimle sürer.
      _photoLocked = true;
    }
  }

  @override
  Map<String, dynamic> toJson() => {
    'v': 1,
    'size': _size,
    'order': _order,
    'moves': _moves,
    if (_startedAt case final s?) 'startedAt': s.millisecondsSinceEpoch,
    'durationMs': ?_durationMs,
    if (_photo case final p?) 'photo': {'id': p.id, 'title': p.title, 'url': p.imageUrl},
  };

  @override
  GameFinish summary() => GameFinish(
    sessionId: 'puzzle-$day',
    durationMs: _durationMs ?? 0,
    moves: _moves,
    score: _moves,
    summary: 'Bursa Yapbozu · $_moves hamle',
  );

  /// Yeni güne geçildiyse günün fotoğraf listesi yeniden alınır.
  @override
  void checkDay() {
    final before = day;
    super.checkDay();
    if (day != before) unawaited(loadPhoto());
  }

  /// Günün fotoğrafını alır (gün başlamışsa ya da bittiyse kayıttaki kalır). Liste alınamazsa çizimle oynanır.
  Future<void> loadPhoto() async {
    if (_photoLocked || finished || _loadingPhoto) return;
    final day = this.day;
    _loadingPhoto = true;
    notify();
    final r = await repo.puzzlePhotos();
    if (isDisposed || day != this.day) return;
    // Aynı adres iki kez denenmesin.
    final seen = <String>{};
    _candidates = [
      for (final p in r.dataOrNull ?? const <PuzzlePhoto>[])
        if (p.imageUrl.isNotEmpty && seen.add(p.imageUrl)) p,
    ];
    _photo = _candidates.firstOrNull;
    _loadingPhoto = false;
    notify();
  }

  /// [failed] yüklenemedi: oyun başlamadıysa sıradaki aday, o da yoksa çizim. Oyun başladıysa resim değişmez,
  /// [photoError] açılır. Eski bir fotoğrafın geç gelen hatası yok sayılır.
  void photoFailed(PuzzlePhoto failed) {
    final current = _photo;
    if (current == null || current.imageUrl != failed.imageUrl) return;
    if (_photoLocked) {
      if (finished || _photoError) return;
      _photoError = true;
      notify();
      return;
    }
    final i = _candidates.indexWhere((c) => c.imageUrl == current.imageUrl);
    _photo = i >= 0 && i + 1 < _candidates.length ? _candidates[i + 1] : null;
    notify();
  }

  /// Başlanmış oyunun fotoğrafını yeniden dener.
  void retryPhoto() {
    if (!_photoError) return;
    _photoError = false;
    _photoAttempt++;
    notify();
  }

  /// Dokunma: ilk dokunuş parçayı seçer, ikincisi yer değiştirir; seçili parçaya yeniden dokunmak seçimi kaldırır.
  void tap(int position) {
    if (!_playable || !_valid(position) || isPlaced(position)) return;
    final s = _selected;
    if (s == null) {
      _selected = position;
      notify();
      return;
    }
    if (s == position) {
      _selected = null;
      notify();
      return;
    }
    unawaited(swap(s, position));
  }

  /// İki konumdaki parçaları değiştirir (yerine oturmuş parça kımıldamaz). Durum hemen değişir; kayıt ve bitişte
  /// sonuç gönderimi beklenir.
  Future<void> swap(int a, int b) async {
    if (!_playable || a == b || !_valid(a) || !_valid(b) || isPlaced(a) || isPlaced(b)) return;
    _startedAt ??= now;
    _photoLocked = true;
    final next = [..._order];
    final t = next[a];
    next[a] = next[b];
    next[b] = t;
    _order = next;
    _moves++;
    _selected = null;
    if (solved) {
      _durationMs = now.difference(_startedAt!).inMilliseconds;
      await complete();
      return;
    }
    notify();
    await save();
  }
}
