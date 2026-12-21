import 'dart:async';
import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/quiz_tour.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../buan/tasks/quiz/view_model/quiz_view_model.dart' show OptionMark;
import '../data/bursa_questions.dart';
import 'bursa_quiz_round.dart';
import 'quiz_problem_state.dart';

export 'bursa_quiz_round.dart';

/// Saniyelik sayaç üreticisi (testte sahte zamanlayıcı verilir).
typedef PeriodicTimerFactory = Timer Function(Duration period, void Function(Timer timer) onTick);

/// "Bursa Bilgi Yarışması", puansız.
///
/// - Canlı ([tour] true; web `docs/entegrasyon/mobil-bilgi-yarismasi.md` §2): oyun açılınca sunucu turu başlar
///   (`POST …/tur`), sorular gelen sırayla (kolaydan zora) sorulur. Şık seçilince sunucu denetler (`POST …/tur/denetim`)
///   ve doğru şıkkı, açıklamayı o anda döner; doğru sayısını uygulama sayar. Denetim hatasında seçilen şık kilitli
///   kalır, [resend] aynı şıkla gider (sunucu aynı sonucu döner). Gömülü banka kullanılmaz (ortak karar 0048).
/// - Demo ([tour] false): uygulamadaki [bank] cihazda karıştırılıp oynanır.
/// [questionCount] soru, soru başına [secondsPerQuestion] sn (Kolay Mod'da [timed] false → sayaç yok); süre biterse
/// yanlış sayılır. Bitince sonuç bir kez bildirilir.
class BursaQuizViewModel extends BaseViewModel with QuizProblemState, QuizResultState, QuizCountdownState {
  BursaQuizViewModel(
    this._repo, {
    this.gameId = GameIds.quiz,
    this.bank = bursaQuestions,
    this.questionCount = 10,
    this.passMark = 6,
    this.secondsPerQuestion = 15,
    this.timed = true,
    this.tour = false,
    this.language = 'tr',
    math.Random? random,
    DateTime Function()? clock,
    PeriodicTimerFactory? periodic,
  }) : _random = random ?? math.Random(),
       _clock = clock ?? DateTime.now,
       _periodic = periodic ?? Timer.periodic {
    tour ? unawaited(_startTour()) : _deal([...bank]..shuffle(_random));
  }

  final GamesRepository _repo;
  final String gameId;
  final List<BursaQuestion> bank;
  final int questionCount;

  /// Başarı eşiği ([questionCount] soruda en az bu kadar doğru).
  final int passMark;
  final int secondsPerQuestion;
  final bool timed;

  /// Canlı sunucu turu mu (false: demo bankası).
  final bool tour;

  /// Turun dili (`tr`/`en`).
  final String language;
  final math.Random _random;
  final DateTime Function() _clock;
  final PeriodicTimerFactory _periodic;

  List<BursaQuizRound> _rounds = const [];
  QuizTour? _tour;
  int _gen = 0;
  bool _loading = false;
  int _index = 0;
  int? _picked;
  bool _answered = false;
  bool _timedOut = false;
  int _correct = 0;
  DateTime _startedAt = DateTime.now();
  DateTime? _endedAt;
  bool _finished = false;
  String _sessionId = '';

  QuizCheck? _check;
  bool _checking = false;

  @override
  DateTime now() => _clock();
  @override
  Timer periodicTimer(Duration period, void Function(Timer timer) onTick) => _periodic(period, onTick);

  /// Tur başlatılıyor (ekran bekleme gösterir).
  bool get loading => _loading;

  /// Oyun kapalı (503 `…_kapali` ya da turda soru yok): ekran "şu an kapalı" gösterir.
  bool get unavailable => problem == QuizProblem.closed;

  /// Tur başlatılamadı (soru yok): [problem] ekranı.
  bool get startFailed => _rounds.isEmpty && !_loading && problem != null && !unavailable;

  /// Şık denetleniyor (şıklar kilitli).
  bool get checking => _checking;
  List<BursaQuizRound> get rounds => _rounds;
  int get total => _rounds.length;
  int get index => _index;
  BursaQuizRound get round => _rounds[_index];
  bool get isLast => _index >= total - 1;

  /// Seçilen şıkkın ekrandaki yeri (süre dolduysa null). Canlı turda denetim bitene dek seçim kilitli.
  int? get picked => _picked;
  bool get answered => _answered;
  bool get timedOut => _timedOut;

  /// Seçim bekliyor: şıklara dokunulabilir.
  bool get canAnswer => !_answered && _picked == null && !_finished;

  /// Doğru şıkkın ekrandaki yeri; canlı turda denetimden önce ya da soru başka şıkla cevaplanmışsa (409) null.
  int? get correctSlot {
    final slot = tour ? round.optionIds!.indexOf(_check?.correctOptionId ?? '') : round.correctSlot;
    return slot < 0 ? null : slot;
  }

  bool get isCorrect => _answered && (tour ? _check?.correct ?? false : _picked == round.correctSlot);

  /// Cevaptan sonraki bilgi; canlıda `aciklama` boşsa null (bilgi kutusu çizilmez).
  String? info({required bool en}) {
    final text = tour ? _check?.explanation : round.question.info(en: en);
    return text == null || text.isEmpty ? null : text;
  }

  int get correctCount => _correct;

  /// Kalan saniye; sayaçsız oyunda null.
  int? get secondsLeft => timed ? countdownSeconds : null;
  bool get finished => _finished;

  /// Başarı için gereken doğru: havuz küçükse ([total] < [questionCount]) eşik orantılı.
  int get requiredCorrect => total >= questionCount || total == 0 ? passMark : (passMark * total / questionCount).ceil();
  bool get success => _correct >= requiredCorrect;
  String get sessionId => _sessionId;

  OptionMark markOf(int slot) {
    if (!_answered) return OptionMark.idle;
    final correct = correctSlot;
    if (correct == null) return OptionMark.idle;
    if (slot == correct) return OptionMark.correct;
    return slot == _picked ? OptionMark.wrong : OptionMark.idle;
  }

  Future<void> _startTour() async {
    final gen = ++_gen;
    _loading = true;
    clearProblem();
    _rounds = const [];
    stopCountdown();
    notify();
    final r = await _repo.startQuizTour(count: questionCount, language: language);
    if (isDisposed || gen != _gen) return;
    _loading = false;
    switch (r) {
      case Success(:final data) when data.questions.isNotEmpty:
        _tour = data;
        _deal(data.questions);
      case Success():
        setProblem(QuizProblem.closed, const UnavailableException()); // yayında soru yok
      case Failure(:final error):
        setProblem(QuizProblem.of(error), error);
    }
    notify();
  }

  void _deal(List<Object> source) {
    _rounds = [
      for (final q in source.take(questionCount))
        if (q is QuizTourQuestion)
          BursaQuizRound.tour(q)
        else if (q is BursaQuestion)
          BursaQuizRound(q, [for (var i = 0; i < q.optionsTr.length; i++) i]..shuffle(_random)),
    ];
    _index = 0;
    _correct = 0;
    _finished = false;
    resetResult();
    _endedAt = null;
    _startedAt = _clock();
    _sessionId = 'quiz-${_startedAt.microsecondsSinceEpoch}-${_random.nextInt(1000000)}';
    _resetQuestion();
  }

  void _resetQuestion() {
    _picked = null;
    _answered = false;
    _timedOut = false;
    _check = null;
    _checking = false;
    clearProblem();
    stopCountdown();
    if (timed) startCountdown(secondsPerQuestion, _periodic);
  }

  @override
  bool get countdownPaused => _answered || _picked != null;

  @override
  void onTimeUp() {
    _timedOut = true;
    _answered = true;
  }

  /// Şık seçildi ([slot] ekrandaki yer). Canlı turda seçim kilitlenir, sunucu denetler.
  void answer(int slot) {
    if (!canAnswer) return;
    _picked = slot;
    stopCountdown();
    if (!tour) {
      if (slot == round.correctSlot) _correct++;
      _answered = true;
      notify();
      return;
    }
    unawaited(_sendCheck());
  }

  /// Denetim hatasından sonra aynı şıkla yeniden gönderir (hız sınırında süre dolunca).
  Future<void> resend() async {
    if (_finished || _rounds.isEmpty || !tour || _answered || _picked == null || _checking) return;
    if (!(problem?.retryable ?? false) || retryInSeconds > 0) return;
    await _sendCheck();
  }

  Future<void> _sendCheck() async {
    final t = _tour;
    final slot = _picked;
    if (t == null || slot == null) return;
    final gen = _gen;
    final question = round.question.id;
    _checking = true;
    clearProblem();
    notify();
    final r = await _repo.checkQuizAnswer(tourId: t.id, questionId: question, optionId: round.optionIds![slot]);
    if (isDisposed || gen != _gen || round.question.id != question) return;
    _checking = false;
    switch (r) {
      case Success(:final data):
        _check = data;
        _answered = true;
        if (data.correct) _correct++;
      case Failure(:final error):
        final p = QuizProblem.of(error);
        // 409: soru bu turda başka şıkla cevaplanmış → cevaplandı sayılır (doğru sayılmaz), ilerlenir.
        if (p == QuizProblem.alreadyChecked) _answered = true;
        setProblem(p, error);
    }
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

  Future<void> _submit() => submitResult(
    () => _repo.finish(
      gameId,
      GameFinish(
        sessionId: _sessionId,
        durationMs: (_endedAt ?? _clock()).difference(_startedAt).inMilliseconds,
        moves: total,
        score: _correct,
        success: success,
        summary: 'Bilgi Yarışması · $_correct/$total',
      ),
    ),
  );

  /// Gönderim hatasında aynı oturum kimliğiyle yeniden dener.
  Future<void> retrySubmit() async {
    if (_finished && result == null && !submitting) await _submit();
  }

  /// Yeni oyun: canlıda yeni tur (tur düştüğünde "Yeni tur" da bu), demoda yeniden karıştırılmış banka.
  void restart() {
    if (submitting || _loading) return;
    if (tour) {
      unawaited(_startTour());
      return;
    }
    _deal([...bank]..shuffle(_random));
    notify();
  }
}
