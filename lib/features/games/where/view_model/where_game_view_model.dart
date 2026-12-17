import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/utils/day_key.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../data/services/live/mappers/place_mappers.dart';
import '../where_scoring.dart';

/// Bitmiş bir turun özeti.
class WhereRoundResult {
  const WhereRoundResult({required this.round, required this.meters, required this.score});

  final WhereRound round;
  final int meters;
  final int score;

  LatLng get answer => LatLng(round.lat, round.lng);
}

/// "Nerede Bu?": turları yükler; her turda iğne → onay → gerçek konum/uzaklık → sonraki tur.
/// Son turdan sonra toplam skoru bir kez bildirir (BU'AN sunucuda/görevde sınırlı).
///
/// Turlar herkese gün boyu aynı (canlıda gün tohumlu, mock'ta sabit). Cevabı açılan turların kimliği güne özgü
/// anahtarla cihazda saklanır; dağıtılan turlardan biri bugün zaten açıldıysa oyun [practice] olur ve puan istenmez
/// (yoksa kaybedip cevapları gören kullanıcı aynı turları yeniden oynayıp tam puan alırdı).
///
/// "Doğru" şartı panelden ([threshold], en çok puanın en az yüzde kaçı; verilmezse varsayılan %50): Günün Turu'ndaki
/// doğru/kaçtı ve sonuç ekranının kutlaması buna göre.
class WhereGameViewModel extends LoadableViewModel<List<WhereRound>> {
  WhereGameViewModel(this._repo, {CacheStore? store, math.Random? random, DateTime Function()? clock, int? threshold})
    : _store = store,
      _random = random ?? math.Random(),
      _clock = clock ?? DateTime.now,
      threshold = GameThreshold.defaults[GameIds.whereIsIt]!.clamp(threshold);

  /// `user.` önekli: çıkışta ve hesap değişiminde ([CacheStore.clearApiCache]) silinir, başka kullanıcıya geçmez.
  static const storagePrefix = 'user.game.where.';

  final GamesRepository _repo;

  /// Verilmezse (eski testler) görülen turlar yalnız bu ekran açıkken bellekte tutulur.
  final CacheStore? _store;
  final math.Random _random;
  final DateTime Function() _clock;

  /// "Doğru" için en çok puanın en az yüzde kaçı (sınırlara kırpılmış).
  final int threshold;

  /// [_seenDay] günü cevabı açılmış tur anahtarları.
  final Set<String> _seen = {};
  String? _seenDay;

  /// Turların dağıtıldığı gün (gece yarısı geçince "tekrar oyna" yeni günün turlarını çeker).
  String? _dealtDay;
  bool _practice = false;

  int _index = 0;
  LatLng? _guess;
  final List<WhereRoundResult> _results = [];
  bool _hintOpen = false;
  bool _finished = false;
  DateTime? _startedAt;
  String _sessionId = '';
  bool _submitting = false;
  bool _submitFailed = false;
  GameScoreResult? _result;

  List<WhereRound> get rounds => state.dataOrNull ?? const [];
  int get index => _index;
  int get roundCount => rounds.length;
  WhereRound? get current => _index < rounds.length ? rounds[_index] : null;
  bool get isLastRound => _index >= rounds.length - 1;

  /// Bu turdaki iğne (onaydan sonra da gösterilir).
  LatLng? get guess => _guess;

  /// Bu tur onaylandı mı (gerçek konum açık)?
  bool get revealed => _results.length > _index;
  WhereRoundResult? get currentResult => revealed ? _results[_index] : null;
  List<WhereRoundResult> get results => List.unmodifiable(_results);

  bool get hintOpen => _hintOpen;
  bool get finished => _finished;
  int get total => _results.fold(0, (s, r) => s + r.score);
  int get maxTotal => WhereScoring.maxTotal(roundCount);

  /// "Doğru" için gereken en az toplam puan (ör. 3 tur, %50 → 1.500).
  int get goal => WhereScoring.goal(roundCount, threshold);
  bool get success => WhereScoring.isSuccess(total, roundCount, percent: threshold);
  bool get canConfirm => _guess != null && !revealed && !_finished;

  bool get submitting => _submitting;
  bool get submitFailed => _submitFailed;
  GameScoreResult? get result => _result;
  String get sessionId => _sessionId;

  /// Bu turlardan biri bugün zaten açıldı: oyun pratik, puan istenmez (günün ilk denemesi puanlı kalır).
  bool get practice => _practice;

  /// "Tekrar oyna" pratik mi açar (bugün bu turlardan biri açıldı; gün değiştiyse yeni turlar puanlı gelir)?
  bool get restartIsPractice => dayKeyOf(_clock()) == _dealtDay && rounds.any((r) => _seen.contains(_roundKey(r)));

  DateTime get now => _clock();

  /// Turların gün anahtarı (`yyyy-MM-dd`; turlar dağıtılmadıysa boş). Başlık ve paylaşım etiketi `dayLabelOf` ile.
  String get day => _dealtDay ?? '';

  /// Yeni yerlerin geleceği an: turların gününün ertesi gece yarısı.
  DateTime? get nextRoundsAt {
    final d = DateTime.tryParse(_dealtDay ?? '');
    return d == null ? null : DateTime(d.year, d.month, d.day + 1);
  }

  /// Biten turlardaki en kısa uzaklık (metre).
  int? get closestMeters => _results.isEmpty ? null : _results.map((r) => r.meters).reduce(math.min);

  /// Biten turların ortalama uzaklığı (metre).
  int? get averageMeters => _results.isEmpty ? null : (_results.fold(0, (s, r) => s + r.meters) / _results.length).round();

  /// Paylaşım ızgarası, tur başına bir kare: 🟩 en az 750 puan, 🟨 puan aldı, ⬜ puan yok.
  String get shareGrid => [
    for (final r in _results)
      r.score * 4 >= WhereScoring.maxPerRound * 3
          ? '🟩'
          : r.score > 0
          ? '🟨'
          : '⬜',
  ].join();

  @override
  Future<ApiResult<List<WhereRound>>> fetch() => _repo.whereRounds();

  @override
  bool isEmpty(List<WhereRound> data) => data.isEmpty;

  @override
  Future<void> load() async {
    await super.load();
    if (isDisposed) return;
    _reset();
    _deal();
    notify();
  }

  String get _key => '$storagePrefix$_seenDay';

  /// Turun saklanan anahtarı: kimlik; boşsa ad ve konum.
  static String _roundKey(WhereRound r) => r.id.isNotEmpty ? r.id : '${r.title}@${r.lat},${r.lng}';

  /// Tekrar koruması anahtarı (`GameFinish.contentKey`): günün yerlerinin anahtarları, sıralı, `|` ile. Aynı yerler
  /// başka sırayla gelse de aynı anahtar; dilden bağımsız (kimlik). Tur yoksa null.
  static String? contentKeyOf(List<WhereRound> rounds) => rounds.isEmpty ? null : ([for (final r in rounds) _roundKey(r)]..sort()).join('|');

  String? get contentKey => contentKeyOf(rounds);

  /// Gün değiştiyse bugünün kaydını okur, bir önceki günün kaydını siler.
  void _syncDay() {
    final today = _clock();
    final day = dayKeyOf(today);
    if (day == _seenDay) return;
    _seenDay = day;
    _seen.clear();
    final ids = _store?.readJson(_key)?['ids'];
    if (ids is List) _seen.addAll(ids.whereType<String>());
    unawaited(_store?.remove('$storagePrefix${dayKeyOf(DateTime(today.year, today.month, today.day - 1))}'));
  }

  /// Dağıtılan turlardan biri bugün açıldıysa bu deneme pratik.
  void _deal() {
    _syncDay();
    _dealtDay = _seenDay;
    _practice = rounds.any((r) => _seen.contains(_roundKey(r)));
  }

  /// Cevabı açılan turu bugünün kaydına yazar (1. turu görüp çıkmak da cevabı öğrenmektir).
  void _markSeen(WhereRound round) {
    _syncDay();
    if (!_seen.add(_roundKey(round))) return;
    unawaited(_store?.writeJson(_key, {'v': 1, 'ids': _seen.toList()}));
  }

  void _reset() {
    _index = 0;
    _guess = null;
    _results.clear();
    _hintOpen = false;
    _finished = false;
    _startedAt = null;
    _submitting = false;
    _submitFailed = false;
    _result = null;
    _sessionId = 'where-${_clock().microsecondsSinceEpoch}-${_random.nextInt(1000000)}';
  }

  /// Yeni oturum, aynı turlar: cevaplar artık görüldüğü için bugün pratik olarak oynanır.
  /// Gün değiştiyse yeni günün turları yüklenir.
  void restart() {
    if (_submitting) return;
    if (_dealtDay != null && dayKeyOf(_clock()) != _dealtDay) {
      unawaited(load());
      return;
    }
    _reset();
    _deal();
    notify();
  }

  /// Haritaya dokunuş: iğne düşer ya da taşınır (onaydan sonra yok sayılır).
  void placeGuess(LatLng point) {
    if (current == null || revealed || _finished) return;
    _startedAt ??= _clock();
    _guess = point;
    notify();
  }

  void showHint() {
    if (_hintOpen) return;
    _hintOpen = true;
    notify();
  }

  /// "Tahmin et": uzaklığı ve tur puanını hesaplar, gerçek konumu açar.
  void confirm() {
    final round = current;
    final g = _guess;
    if (round == null || g == null || !canConfirm) return;
    final meters = PlaceMappers.distanceMeters(g.latitude, g.longitude, round.lat, round.lng);
    _results.add(WhereRoundResult(round: round, meters: meters, score: WhereScoring.roundScore(meters)));
    _markSeen(round);
    notify();
  }

  /// "Sonraki tur" / son turda "Sonucu gör" (skoru gönderir).
  Future<void> next() async {
    if (!revealed || _finished) return;
    if (!isLastRound) {
      _index++;
      _guess = null;
      _hintOpen = false;
      notify();
      return;
    }
    _finished = true;
    // Pratik oyun sunucuya gitmez: puan istenmez, "yeniden gönder" de çıkmaz.
    if (_practice) {
      notify();
      return;
    }
    await _submit();
  }

  Future<void> _submit() async {
    _submitting = true;
    _submitFailed = false;
    notify();
    final ms = _clock().difference(_startedAt ?? _clock()).inMilliseconds;
    final r = await _repo.finish(
      GameIds.whereIsIt,
      GameFinish(
        sessionId: _sessionId,
        durationMs: ms,
        moves: roundCount,
        score: total,
        success: success,
        summary: WhereScoring.summary(total),
        contentKey: contentKey,
      ),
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
    if (_finished && !_practice && _result == null && !_submitting) await _submit();
  }
}
