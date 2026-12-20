import 'dart:async';
import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../buan/tasks/quiz/view_model/quiz_view_model.dart' show OptionMark;
import '../data/bursa_questions.dart';

/// Saniyelik sayaç üreticisi (testte sahte zamanlayıcı verilir).
typedef PeriodicTimerFactory = Timer Function(Duration period, void Function(Timer timer) onTick);

/// Bir tur: soru + şıkların gösterim sırası ([order][slot] = bankadaki şık indeksi).
class BursaQuizRound {
  const BursaQuizRound(this.question, this.order);

  final BursaQuestion question;
  final List<int> order;

  /// Doğru şıkkın ekrandaki yeri.
  int get correctSlot => order.indexOf(question.correct);

  /// Ekrandaki sıraya göre şık metinleri.
  List<String> options({required bool en}) {
    final all = question.options(en: en);
    return [for (final i in order) all[i]];
  }
}

/// "Bursa Bilgi Yarışması" — cihaz içinde oynanır. Sorular sunucu havuzundan rastgele gelir ([remote]); sunucu zorlukları
/// karıştırıp kolaydan zora sıralar, sorular bu sırayla sorulur. Havuz alınamazsa ya da [questionCount]'tan az soru dönerse
/// demo modunda uygulamadaki [bank] karıştırılarak kullanılır; canlıda ([bankFallback] false) gömülü banka kullanılmaz
/// (ortak karar 0048), oyun [unavailable] olur ve ekran "şu an kapalı" der. Sunucu uç D3'ten beri doğru şıkkı
/// göndermediğinden (`docs/entegrasyon/mobil-bilgi-yarismasi.md`; puansız oyun için cevap denetleme ucu yok) canlıda
/// sorular eşleyicide atlanır. [questionCount] soru, karışık şıklar,
/// soru başına [secondsPerQuestion] sn (Kolay Mod'da [timed] false → sayaç yok). Süre biterse yanlış sayılır.
/// Bitince sonuç bir kez bildirilir; puan sunucuda (BU'AN görevinde) belirlenir.
class BursaQuizViewModel extends BaseViewModel {
  BursaQuizViewModel(
    this._repo, {
    this.gameId = GameIds.quiz,
    this.bank = bursaQuestions,
    this.questionCount = 10,
    this.passMark = 6,
    this.secondsPerQuestion = 15,
    this.timed = true,
    this.remote = true,
    this.bankFallback = true,
    this.language = 'tr',
    math.Random? random,
    DateTime Function()? clock,
    PeriodicTimerFactory? periodic,
  }) : _random = random ?? math.Random(),
       _clock = clock ?? DateTime.now,
       _periodic = periodic ?? Timer.periodic {
    if (remote) {
      unawaited(_load());
    } else {
      _deal(bank);
    }
  }

  final GamesRepository _repo;
  final String gameId;
  final List<BursaQuestion> bank;
  final int questionCount;

  /// Başarı eşiği (en az bu kadar doğru).
  final int passMark;
  final int secondsPerQuestion;
  final bool timed;

  /// Sorular önce sunucudan istensin mi (testte false: doğrudan [bank]).
  final bool remote;

  /// Sunucu yeterli soru vermezse gömülü [bank]'a düşülsün mü (yalnız demo/mock; canlıda false).
  final bool bankFallback;

  /// Sunucudan istenen soru dili (`tr`/`en`).
  final String language;
  final math.Random _random;
  final DateTime Function() _clock;
  final PeriodicTimerFactory _periodic;

  List<BursaQuizRound> _rounds = const [];
  bool _loading = false;
  int _index = 0;
  int? _picked;
  bool _answered = false;
  bool _timedOut = false;
  int _correct = 0;
  int _secondsLeft = 0;
  Timer? _timer;
  DateTime _startedAt = DateTime.now();
  DateTime? _endedAt;
  bool _finished = false;
  bool _submitting = false;
  GameScoreResult? _result;
  bool _submitFailed = false;
  String _sessionId = '';

  /// Sorular sunucudan yükleniyor (ekran bekleme gösterir).
  bool get loading => _loading;

  bool _unavailable = false;

  /// Oynatılacak soru yok (canlıda sunucu yeterli soru vermedi): ekran "şu an kapalı" gösterir.
  bool get unavailable => _unavailable;
  List<BursaQuizRound> get rounds => _rounds;
  int get total => _rounds.length;
  int get index => _index;
  BursaQuizRound get round => _rounds[_index];
  bool get isLast => _index >= total - 1;

  /// Seçilen şıkkın ekrandaki yeri (süre dolduysa null).
  int? get picked => _picked;
  bool get answered => _answered;
  bool get timedOut => _timedOut;
  bool get isCorrect => _answered && _picked == round.correctSlot;
  int get correctCount => _correct;

  /// Kalan saniye; sayaçsız oyunda null.
  int? get secondsLeft => timed ? _secondsLeft : null;
  bool get finished => _finished;
  bool get success => _correct >= passMark;
  bool get submitting => _submitting;
  GameScoreResult? get result => _result;
  bool get submitFailed => _submitFailed;
  String get sessionId => _sessionId;

  OptionMark markOf(int slot) {
    if (!_answered) return OptionMark.idle;
    if (slot == round.correctSlot) return OptionMark.correct;
    return slot == _picked ? OptionMark.wrong : OptionMark.idle;
  }

  /// Sunucu havuzundan soru ister; yetmezse demo modunda yedek bankayla oynatır, canlıda oyunu kapalı gösterir (oyun
  /// hiç beklemede kalmaz).
  Future<void> _load() async {
    _loading = true;
    _unavailable = false;
    notify();
    final r = await _repo.quizQuestions(count: questionCount, language: language);
    if (isDisposed) return;
    final fetched = r.dataOrNull ?? const <BursaQuestion>[];
    _loading = false;
    // Sunucunun sırası korunur (kolaydan zora; web `docs/entegrasyon/mobil-bilgi-yarismasi.md`).
    if (fetched.length >= questionCount) {
      _deal(fetched, keepOrder: true);
    } else if (bankFallback) {
      _deal(bank);
    } else {
      _timer?.cancel();
      _timer = null;
      _rounds = const [];
      _unavailable = true;
    }
    notify();
  }

  void _deal(List<BursaQuestion> source, {bool keepOrder = false}) {
    final picks = keepOrder ? source : ([...source]..shuffle(_random));
    _rounds = [
      for (final q in picks.take(questionCount)) BursaQuizRound(q, [for (var i = 0; i < q.optionsTr.length; i++) i]..shuffle(_random)),
    ];
    _index = 0;
    _correct = 0;
    _finished = false;
    _submitting = false;
    _result = null;
    _submitFailed = false;
    _endedAt = null;
    _startedAt = _clock();
    _sessionId = 'quiz-${_startedAt.microsecondsSinceEpoch}-${_random.nextInt(1000000)}';
    _resetQuestion();
  }

  void _resetQuestion() {
    _picked = null;
    _answered = false;
    _timedOut = false;
    _timer?.cancel();
    _timer = null;
    if (!timed) return;
    _secondsLeft = secondsPerQuestion;
    _timer = _periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (isDisposed || _answered) return;
    _secondsLeft = math.max(0, _secondsLeft - 1);
    if (_secondsLeft == 0) {
      _timedOut = true;
      _lock();
    }
    notify();
  }

  void _lock() {
    _answered = true;
    _timer?.cancel();
    _timer = null;
  }

  /// Şık seçildi ([slot] ekrandaki yer).
  void answer(int slot) {
    if (_answered || _finished) return;
    _picked = slot;
    if (slot == round.correctSlot) _correct++;
    _lock();
    notify();
  }

  /// "Sonraki" / son soruda "Sonucu gör".
  Future<void> next() async {
    if (!_answered || _finished) return;
    if (!isLast) {
      _index++;
      _resetQuestion();
      notify();
      return;
    }
    _finished = true;
    _endedAt = _clock();
    await _submit();
  }

  Future<void> _submit() async {
    _submitting = true;
    _submitFailed = false;
    notify();
    final r = await _repo.finish(
      gameId,
      GameFinish(
        sessionId: _sessionId,
        durationMs: (_endedAt ?? _clock()).difference(_startedAt).inMilliseconds,
        moves: total,
        score: _correct,
        success: success,
        summary: 'Bilgi Yarışması · $_correct/$total',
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

  /// Gönderim hatasında aynı oturum kimliğiyle yeniden dener.
  Future<void> retrySubmit() async {
    if (_finished && _result == null && !_submitting) await _submit();
  }

  /// Yeni oyun: yeni sorular, yeni oturum.
  void restart() {
    if (_submitting || _loading) return;
    if (remote) {
      unawaited(_load());
      return;
    }
    _deal(bank);
    notify();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
