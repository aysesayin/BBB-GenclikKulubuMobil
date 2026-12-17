import 'dart:math' as math;

import '../../../../core/utils/day_key.dart' show dayNumberOf;
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../view_model/daily_game_view_model.dart';
import '../data/group_bank.dart';

/// Gönderimden sonra ekranda kalan kısa uyarı (bir sonraki seçimde kalkar).
enum GroupsNotice { oneAway, alreadyTried, wrong }

/// Dörtlü Bul: 16 kelimede 4 gizli grup. 4 kelime seçilip gönderilir; doğruysa grup açılır, değilse bir hata hakkı
/// gider (3'ü aynı gruptansa "Bir kelime eksik!"). 4 hatada oyun biter, kalan gruplar gösterilir.
///
/// "Doğru" şartı panelden (karar 17 Ara, [GameThreshold]): 4 grup en çok [threshold] hatayla bulunmalı. Oyun yine
/// [maxMistakes] hatada biter; şart yalnız turdaki doğru/kaçtı'yı ([success]) belirler.
class GroupsViewModel extends DailyGameViewModel {
  GroupsViewModel(
    super.repo,
    super.store, {
    super.clock,
    this.maxMistakes = defaultMaxMistakes,
    int? threshold,
    math.Random? random,
  }) : _random = random ?? math.Random(),
       _preferredThreshold = _rule.clamp(threshold),
       super(gameId: GameIds.groups, storagePrefix: storagePrefixValue) {
    startDay();
  }

  static const storagePrefixValue = 'user.game.groups.';
  static const defaultMaxMistakes = 4;

  static final _rule = GameThreshold.defaults[GameIds.groups]!;

  /// Paylaşımda grup renkleri (kolaydan zora).
  static const shareColors = ['🟨', '🟩', '🟦', '🟪'];

  final int maxMistakes;
  final math.Random _random;

  /// Paneldeki eşik (yeni gün bununla başlar).
  final int _preferredThreshold;

  late GroupPuzzle _puzzle;
  List<String> _board = const [];
  final List<String> _selected = [];
  final List<int> _solved = [];
  final List<List<int>> _guesses = [];
  final Set<String> _tried = {};
  int _mistakes = 0;
  late int _threshold;
  GroupsNotice? _notice;
  DateTime? _startedAt;
  int? _durationMs;

  GroupPuzzle get puzzle => _puzzle;

  /// Henüz açılmamış kelimeler, ekrandaki sırayla.
  List<String> get board => List.unmodifiable(_board);
  List<String> get selected => List.unmodifiable(_selected);
  int get mistakes => _mistakes;
  int get mistakesLeft => math.max(0, maxMistakes - _mistakes);
  GroupsNotice? get notice => _notice;

  /// Oyun süresi (ilk dokunuştan bitişe); bitmemiş ya da eski kayıtta sıfır.
  Duration get duration => Duration(milliseconds: _durationMs ?? 0);

  /// Bulunan gruplar (bulunma sırasıyla).
  List<PuzzleGroup> get solvedGroups => [for (final i in _solved) _puzzle.groups[i]];

  /// Kaybedince gösterilen, bulunamamış gruplar (zorluk sırasıyla).
  List<PuzzleGroup> get missedGroups => lost
      ? [
          for (var i = 0; i < _puzzle.groups.length; i++)
            if (!_solved.contains(i)) _puzzle.groups[i],
        ]
      : const [];

  bool get won => _solved.length == _puzzle.groups.length;
  bool get lost => !won && _mistakes >= maxMistakes;

  /// Tur için "doğru" şartı: en çok kaç hata. Başlanmış gün kayıttaki eşikle sürer (panel arada değişse de gönderilen
  /// sonuç ile ekrandaki not çelişmesin).
  int get threshold => _threshold;

  /// Turda "doğru": 4 grup bulundu ve en çok [threshold] hatayla.
  bool get success => won && _mistakes <= _threshold;

  /// 4 grup bulundu ama hata şartı tutmadı: oyun kutlanır, sonuç ekranı nedenini nazikçe söyler.
  bool get missedThreshold => won && !success;

  /// Şart oyunun kendi kuralından sıkı mı (oyun ekranı ancak o zaman tur şartını gösterir; varsayılan 3 hata zaten
  /// oyunun sınırı).
  bool get thresholdStricter => _threshold < maxMistakes - 1;

  /// Tekrar koruması anahtarı ([GameFinish.contentKey]): tahtadaki 16 kelime, sıralı, `|` ile.
  String get contentKey => ([..._puzzle.board]..sort()).join('|');

  @override
  bool get finished => won || lost;

  bool isSelected(String word) => _selected.contains(word);
  bool get canSubmit => !finished && _selected.length == GroupBank.groupSize;

  /// Seçili 4 kelime tek bir grubu tamamlıyorsa o grubun sırası (gönderilince açılacak); değilse null. Ekran, doğru
  /// tahminde karoları gönderimden önce bir araya toplamak için bakar; hiçbir şeyi değiştirmez.
  int? get selectedGroup {
    if (_selected.length != GroupBank.groupSize) return null;
    final g = _puzzle.groupOf(_selected.first);
    return _selected.every((w) => _puzzle.groupOf(w) == g) ? g : null;
  }

  /// Seçim daha önce denenmiş bir tahmin (gönderilirse yalnız "zaten denedin" der).
  bool get selectionTried => _tried.contains(_selectionKey);

  /// Tahminin sıradan bağımsız anahtarı.
  String get _selectionKey => ([..._selected]..sort()).join('|');

  /// Tahminlerin renk ızgarası (paylaşım için, kelime içermez). Renk grubun zorluğuna göre, ekrandaki şeritle aynı.
  String get shareGrid => [
    for (final g in _guesses) g.map(_shareColor).join(),
  ].join('\n');

  String _shareColor(int group) {
    final level = group >= 0 && group < _puzzle.groups.length ? _puzzle.groups[group].category.level : 0;
    return shareColors[level.clamp(0, shareColors.length - 1)];
  }

  /// Günün bulmacasının kimliği (grupların kelimeleri). Kayıt başka bir bulmacaya aitse (uygulama güncellemesi kelime
  /// bankasını değiştirdi) okunmaz: grup numaraları yeni bulmacada başka kelimeleri açardı.
  String get _signature => [for (final g in _puzzle.groups) g.words.join(',')].join('|');

  @override
  void resetDay() {
    // Gün anahtarından: saat bu arada gece yarısını geçse de bulmaca kayıtlı günle aynı olsun.
    _puzzle = GroupBank.daily(dayNumberOf(DateTime.parse(day)));
    _board = [..._puzzle.board];
    _selected.clear();
    _solved.clear();
    _guesses.clear();
    _tried.clear();
    _mistakes = 0;
    _threshold = _preferredThreshold;
    _notice = null;
    _startedAt = null;
    _durationMs = null;
  }

  @override
  void restore(Map<String, dynamic> json) {
    if (json['puzzle'] != _signature) return;
    final solved = json['solved'];
    if (solved is List) {
      for (final s in solved) {
        if (s is int && s >= 0 && s < _puzzle.groups.length && !_solved.contains(s)) _solved.add(s);
      }
    }
    if (json['mistakes'] case final int m) _mistakes = m.clamp(0, maxMistakes);
    // Eşik başladığı gibi sürer (eski kayıtta yok: bugünkü eşik).
    if (json['threshold'] case final int t) _threshold = _rule.clamp(t);
    if (json['guesses'] case final List<dynamic> list) {
      for (final g in list) {
        if (g is List) _guesses.add([for (final i in g) if (i is int) i]);
      }
    }
    if (json['tried'] case final List<dynamic> list) _tried.addAll(list.whereType<String>());
    if (json['startedAt'] case final int s) _startedAt = DateTime.fromMillisecondsSinceEpoch(s);
    if (json['durationMs'] case final int d) _durationMs = d;
    final open = {for (final g in solvedGroups) ...g.words};
    _board = [for (final w in _puzzle.board) if (!open.contains(w)) w];
  }

  @override
  Map<String, dynamic> toJson() => {
    'v': 1,
    'puzzle': _signature,
    'solved': _solved,
    'mistakes': _mistakes,
    'threshold': _threshold,
    'guesses': _guesses,
    'tried': _tried.toList(),
    if (_startedAt case final s?) 'startedAt': s.millisecondsSinceEpoch,
    'durationMs': ?_durationMs,
  };

  @override
  GameFinish summary() => GameFinish(
    sessionId: 'groups-$day',
    durationMs: _durationMs ?? 0,
    moves: _guesses.length,
    score: _mistakes,
    success: success,
    summary: 'Dörtlü Bul · $_mistakes hata',
    contentKey: contentKey,
  );

  /// Kelimeyi seç / seçimi kaldır (en çok 4).
  void toggle(String word) {
    if (finished || !_board.contains(word)) return;
    if (!_selected.remove(word)) {
      if (_selected.length >= GroupBank.groupSize) return;
      _selected.add(word);
    }
    _startedAt ??= now;
    _notice = null;
    notify();
  }

  void clearSelection() {
    if (_selected.isEmpty) return;
    _selected.clear();
    _notice = null;
    notify();
  }

  /// Açılmamış kelimeleri karıştırır (yalnız ekranda; kayda girmez, günün bulmacası değişmez).
  void shuffleBoard() {
    if (finished) return;
    _board = [..._board]..shuffle(_random);
    notify();
  }

  /// Seçili 4 kelimeyi tahmin olarak gönderir (sonucun sunucuya gönderimi [submit]'tir).
  Future<void> submitGuess() async {
    if (!canSubmit) return;
    final key = _selectionKey;
    if (_tried.contains(key)) {
      _notice = GroupsNotice.alreadyTried;
      notify();
      return;
    }
    _tried.add(key);
    _startedAt ??= now;
    final groups = [for (final w in _selected) _puzzle.groupOf(w)];
    _guesses.add(groups);
    final counts = <int, int>{};
    for (final g in groups) {
      counts[g] = (counts[g] ?? 0) + 1;
    }
    final best = counts.values.fold(0, math.max);
    if (best == GroupBank.groupSize) {
      _solved.add(groups.first);
      final open = {..._selected};
      _board = [for (final w in _board) if (!open.contains(w)) w];
      _selected.clear();
      _notice = null;
    } else {
      _mistakes++;
      _notice = best == GroupBank.groupSize - 1 ? GroupsNotice.oneAway : GroupsNotice.wrong;
    }
    if (finished) {
      _durationMs = now.difference(_startedAt!).inMilliseconds;
      _selected.clear();
      await complete();
      return;
    }
    notify();
    await save();
  }
}
