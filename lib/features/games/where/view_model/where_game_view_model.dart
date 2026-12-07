import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../data/services/live/mappers/place_mappers.dart';
import '../where_scoring.dart';

/// Bitmiş bir turun özeti.
class WhereRoundResult {
  const WhereRoundResult({required this.round, required this.guess, required this.meters, required this.score});

  final WhereRound round;
  final LatLng guess;
  final int meters;
  final int score;

  LatLng get answer => LatLng(round.lat, round.lng);
}

/// "Nerede Bu?": turları yükler; her turda iğne → onay → gerçek konum/uzaklık → sonraki tur.
/// Son turdan sonra toplam skoru bir kez bildirir (BU'AN sunucuda/görevde sınırlı).
class WhereGameViewModel extends LoadableViewModel<List<WhereRound>> {
  WhereGameViewModel(this._repo, {math.Random? random, DateTime Function()? clock})
    : _random = random ?? math.Random(),
      _clock = clock ?? DateTime.now;

  final GamesRepository _repo;
  final math.Random _random;
  final DateTime Function() _clock;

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
  bool get success => WhereScoring.isSuccess(total, roundCount);
  bool get canConfirm => _guess != null && !revealed && !_finished;

  bool get submitting => _submitting;
  bool get submitFailed => _submitFailed;
  GameScoreResult? get result => _result;
  String get sessionId => _sessionId;

  @override
  Future<ApiResult<List<WhereRound>>> fetch() => _repo.whereRounds();

  @override
  bool isEmpty(List<WhereRound> data) => data.isEmpty;

  @override
  Future<void> load() async {
    await super.load();
    if (isDisposed) return;
    _reset();
    notify();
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

  /// Yeni oturum, aynı turlar (puan zaten günde bir BU'AN göreviyle sınırlı).
  void restart() {
    if (_submitting) return;
    _reset();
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
    _results.add(WhereRoundResult(round: round, guess: g, meters: meters, score: WhereScoring.roundScore(meters)));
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
    if (_finished && _result == null && !_submitting) await _submit();
  }
}
