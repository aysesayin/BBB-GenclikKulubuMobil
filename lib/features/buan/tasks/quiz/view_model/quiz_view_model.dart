import 'dart:async';
import 'dart:math' as math;

import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../data/models/buan_tasks/quiz.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../buan_task_events.dart';

enum OptionMark { idle, correct, wrong }

/// E10 · Cevapla Kazan. Akış: [load] yarışmayı başlatır (canlıda `BILGI_YARISMASI` görevi için sunucu oturumu; sorular
/// hepsi birden gelir, doğru şık gelmez) → soru soru cevap: istemci seçimi ve süreyi gönderir, sunucunun kararını,
/// doğru şıkkı ve açıklamayı gösterir → son soru cevaplanınca bitiş arka planda başlar, [next] ("Sonuçları gör") onu
/// bekleyip sonucu gösterir: puan yalnız sunucunun saydığı doğrulardan, eşik geçildiyse yazılır. Kullanıcı son ekrandan
/// çıkarsa da bitiş gönderilir ([dispose]). Geçemeyen deneme puansızdır ve dönem hakkını tüketmez.
///
/// Sunucu her soruya tek cevap alır (aynı şık yeniden gelirse aynı sonuç, farklı şık 409). Bu yüzden gönderilen seçim
/// saklanır: istek başarısız olursa şıklar açılmaz, [retrySubmit] aynı seçimi (süre dolduysa seçimsiz) yeniden
/// gönderir ([awaitingRetry]). 409 gelirse saklanan seçim bir kez daha gider; yine 409 ise soru "cevaplandı, sonucu
/// bilinmiyor" sayılır ([answeredUnknown]) ve ilerlenir: puanı sunucunun kaydı belirler. Cevap 503 `yarisma_kapali`
/// alırsa (ör. soru havuzdan silindi) yarışma bitirilebilir ([canFinishEarly], [finishNow]).
class QuizViewModel extends LoadableViewModel<Quiz?> {
  QuizViewModel(this._repo, {this.taskId, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final QuizRepository _repo;

  /// Bilgi yarışması görev kodu (rota `?gorev=`); yoksa servis ilk yapılabilir yarışmayı seçer.
  final String? taskId;
  final DateTime Function() _clock;

  /// Sunucunun soru penceresindeki okuma payı (yanıtta `okumaPayiSaniye` yoksa): bir cevap, oturum başından ya da
  /// önceki cevaptan bu yana en çok `azamiCevapSaniye + okuma payı` sn içinde gelmelidir (sözleşme §6.10). Sayaç bu
  /// pencereyi aşmaz.
  static const serverReadingAllowanceSec = 15;

  Quiz? _last;
  int _index = 0;
  String? _picked;
  QuizAnswerResult? _result;
  bool _submitting = false;
  bool _timedOut = false;
  bool _completing = false;
  bool _finished = false;
  int _correct = 0;
  int _awarded = 0;
  QuizResult? _summary;
  DateTime _startedAt = DateTime.now();
  DateTime _windowStart = DateTime.now();
  int? _windowLeftSec;
  AppException? _error;
  AppException? _sessionLost;

  // Bu sorunun gönderilen seçimi (null = süre doldu): sunucuda kaydı olabilir; sonuç alınana dek başka seçim gitmez.
  bool _hasSent = false;
  String? _sent;
  int _sentElapsedMs = 0;

  /// Son gönderim başarısız: şıklar kilitli, [retrySubmit] aynı seçimi yeniden gönderir.
  bool _sendFailed = false;

  /// Son gönderim 503 `yarisma_kapali` aldı: yarışma bitirilebilir.
  bool _closedMidway = false;

  /// Soru sunucuda başka bir seçimle kayıtlı (409): sonuç bilinmiyor, ilerlenebilir.
  bool _answeredUnknown = false;

  /// Bitiş isteği (son soru cevaplanınca arka planda başlar; [next] bunu bekler). Başarısızsa null'a döner.
  Future<ApiResult<QuizResult>>? _completion;

  /// Bitiş sunucuda başarıyla döndü (puan ve dönem hakkı değişti; olay bir kez ateşlendi).
  bool _completed = false;

  /// Her [load]'da artar: önceki denemenin geç gelen bitiş yanıtı yenisini etkilemez.
  int _attempt = 0;

  Quiz? get quiz => state.dataOrNull;

  /// Son okunan yarışma; açılamadıysa (hak doldu, yaş, bitti) boş durumun nedeni ve yeni hakkın açılacağı an buradan.
  Quiz? get closed => _last;
  int get index => _index;
  int get total => quiz?.questions.length ?? 0;
  QuizQuestion? get question => (quiz == null || _index >= total) ? null : quiz!.questions[_index];
  String? get picked => _picked;
  QuizAnswerResult? get result => _result;

  /// Soru geçildi: sunucunun sonucu geldi ya da sonucu bilinmeyen bir kayıt var ([answeredUnknown]).
  bool get answered => _result != null || _answeredUnknown;
  bool get submitting => _submitting;
  bool get timedOut => _timedOut;

  /// Soru sunucuda kayıtlı ama sonucu bilinmiyor (409 `yarisma_zaten_cevaplandi`): nötr not gösterilir.
  bool get answeredUnknown => _answeredUnknown;

  /// Gönderim başarısız oldu: şıklar kilitli, seçim korunuyor; "yeniden gönder" [retrySubmit].
  bool get awaitingRetry => _sendFailed && !answered;

  /// Cevap 503 `yarisma_kapali` aldı: "Yarışmayı bitir" ([finishNow]); cevapsız sorular yanlış sayılır.
  bool get canFinishEarly => _closedMidway && !answered && !_finished;

  /// Şıklar kapalı: cevaplandı, gönderim sürüyor ya da sonucu beklenen bir seçim var.
  bool get optionsLocked => answered || _submitting || _hasSent;

  /// Bitiş isteği sürüyor ("Sonuçları gör" meşgul).
  bool get completing => _completing;
  bool get finished => _finished;
  int get correctCount => _correct;
  bool get isLast => _index >= total - 1;
  AppException? get error => _error;

  /// Oturum kullanılamaz (süresi doldu ya da geçersiz): ekran nedenini yazar, "Yeniden başlat" önerir.
  AppException? get sessionLost => _sessionLost;

  /// Canlıda bilgi yarışması görevi yok ([UnavailableException]): sayfa açık durmaz ("Yakında" çizilmez).
  bool get unavailable => switch (state) {
    ViewError(:final error, cached: null) => isUnavailableError(error),
    _ => false,
  };

  static bool isUnavailableError(AppException e) => e is UnavailableException || e.code == UnavailableException.liveUnavailableCode;

  /// Sunucu kararı; yoksa seçim ile doğru seçenek karşılaştırılır.
  bool get isCorrect => _result != null && (_result!.correct ?? (_picked != null && _picked == _result!.correctOptionId));

  // Sonuç (sunucunun tamamlama yanıtı; alan yoksa ekranın saydığı).
  QuizResult? get summary => _summary;
  int get resultCorrect => _summary?.correct ?? _correct;
  int get resultTotal => _summary?.total ?? total;
  int? get passThreshold => _summary?.passThreshold ?? quiz?.passThreshold;
  bool get passed => _summary?.passed ?? (passThreshold == null || resultCorrect >= passThreshold!);

  /// Kazanılan BU'AN: sunucunun yazdığı (geçtiyse) + varsa soru başına yüklenen.
  int get awardedTotal => _awarded + (passed ? (_summary?.awarded ?? 0) : 0);

  /// Geçti ama puan henüz yazılamadı (sunucu yeniden dener).
  bool get pendingPoints => passed && (_summary?.pending ?? false);

  /// Bu dönem kalan hak: geçen yarışma bir hak tüketir, geçemeyen tüketmez.
  int get remainingAfter {
    final left = quiz?.remainingThisWeek ?? 0;
    return passed ? math.max(0, left - 1) : left;
  }

  /// Bu sorunun sayacı. [extended]: ekran okuyucu ya da Kolay Mod açık → süre iki katı (WCAG 2.2.1; sunucu
  /// `azamiCevapSaniye` = süre × 2 + 2 kabul eder). Sunucu penceresinden kalan süreyi aşmaz.
  int questionSeconds({bool extended = false}) {
    final z = quiz;
    if (z == null) return 0;
    var base = math.max(1, z.timeLimitSec * (extended ? 2 : 1));
    if (z.maxAnswerSec case final max?) base = math.min(base, math.max(1, max));
    final left = _windowLeftSec;
    return left == null ? base : left.clamp(1, base);
  }

  @override
  Future<ApiResult<Quiz?>> fetch() async {
    final r = await _repo.active(taskId: taskId);
    _last = r.dataOrNull;
    return r;
  }

  @override
  bool isEmpty(Quiz? data) => data == null || data.questions.isEmpty || data.remainingThisWeek <= 0;

  /// Yarışmayı (yeniden) başlatır. Önceki yarışmanın soruları yüklenirken görünmesin diye iskeletten başlar.
  @override
  Future<void> load() async {
    _index = 0;
    _correct = 0;
    _awarded = 0;
    _finished = false;
    _completing = false;
    _submitting = false;
    _summary = null;
    _sessionLost = null;
    _error = null;
    _completion = null;
    _completed = false;
    _attempt++;
    state = const ViewIdle();
    await super.load();
    if (isDisposed) return;
    _windowStart = _clock();
    _resetQuestion();
    notify();
  }

  void _resetQuestion() {
    _picked = null;
    _result = null;
    _timedOut = false;
    _hasSent = false;
    _sent = null;
    _sentElapsedMs = 0;
    _sendFailed = false;
    _closedMidway = false;
    _answeredUnknown = false;
    final now = _startedAt = _clock();
    final max = quiz?.maxAnswerSec;
    final reading = quiz?.readingAllowanceSec ?? serverReadingAllowanceSec;
    _windowLeftSec = max == null ? null : max + reading - now.difference(_windowStart).inSeconds;
  }

  /// Şık seçildi. Önceki gönderimin sonucu bilinmiyorsa yeni seçim değil, o seçim yeniden gider.
  Future<void> answer(String optionId) => _submit(optionId);

  /// Süre doldu → seçimsiz gönderilir (sunucu doğru cevabı döner). Sonucu beklenen bir seçim varsa yok sayılır.
  Future<void> timeUp() async {
    if (answered || _submitting || _hasSent) return;
    _timedOut = true;
    await _submit(null);
  }

  /// Başarısız gönderimi aynı seçimle (süre dolduysa seçimsiz) ve aynı süreyle yeniden gönderir; sunucu aynı şıkta
  /// aynı sonucu döner.
  Future<void> retrySubmit() async {
    if (!_hasSent) return;
    await _submit(_sent);
  }

  Future<void> _submit(String? optionId) async {
    final q = question, z = quiz;
    if (q == null || z == null || answered || _submitting || _completing || _sessionLost != null) return;
    if (!_hasSent) {
      _hasSent = true;
      _sent = optionId;
      // Süre seçim anında ölçülür; başarısız isteğin ve yeniden gönderimi beklemenin süresi sayılmaz.
      _sentElapsedMs = _clock().difference(_startedAt).inMilliseconds;
    }
    _picked = _sent;
    _submitting = true;
    notify();
    var r = await _send(z, q);
    if (isDisposed) return;
    if (r case Failure(:final error) when error.code == QuizCodes.alreadyAnswered) {
      // Önceki istek sunucuda hâlâ yazılıyor olabilir (eş zamanlı istekte sunucu kısa süre bekler): aynı seçim bir kez
      // daha gider; kayıtlıysa aynı sonuç döner.
      r = await _send(z, q);
      if (isDisposed) return;
    }
    _submitting = false;
    // Sunucu penceresi cevapla yeniden başlar; cevap seçim anında (ilk gönderimde) yazılmış olabilir.
    final sentAt = _startedAt.add(Duration(milliseconds: _sentElapsedMs));
    switch (r) {
      case Success(:final data):
        _result = data;
        _hasSent = false;
        _sendFailed = false;
        _closedMidway = false;
        _windowStart = sentAt;
        if (data.timedOut) _timedOut = true;
        if (isCorrect) {
          _correct++;
          _awarded += data.awarded;
        }
        if (data.awarded > 0) BuanTaskEvents.changed();
      case Failure(:final error) when _lost(error):
        _sessionLost = error;
      case Failure(:final error) when error.code == QuizCodes.alreadyAnswered:
        // Soru bu oturumda başka bir seçimle kayıtlı; sonuç bilinmiyor. Puanı sunucunun kaydı belirler: ilerlenir.
        _answeredUnknown = true;
        _hasSent = false;
        _sendFailed = false;
        _closedMidway = false;
        _windowStart = sentAt;
      case Failure(:final error):
        // Sunucu cevabı yazmış olabilir: seçim korunur, şıklar açılmaz; aynı seçim yeniden gönderilir. Yarışma
        // kapandıysa (503) neden ekranda yazar, bildirim çıkmaz.
        _sendFailed = true;
        _closedMidway = error.code == QuizCodes.closed;
        if (!_closedMidway) _error = error;
    }
    if (answered && isLast) unawaited(_complete(z.id));
    notify();
  }

  Future<ApiResult<QuizAnswerResult>> _send(Quiz z, QuizQuestion q) =>
      _repo.answer(z.id, questionId: q.id, optionId: _sent, elapsedMs: _sentElapsedMs);

  static bool _lost(AppException e) => QuizCodes.sessionLost.contains(e.code);

  OptionMark markOf(String optionId) {
    final r = _result;
    if (r == null) return OptionMark.idle;
    if (optionId == r.correctOptionId) return OptionMark.correct;
    if (optionId == _picked) return OptionMark.wrong;
    return OptionMark.idle;
  }

  String? get correctLabel {
    final id = _result?.correctOptionId;
    for (final o in question?.options ?? const <QuizOption>[]) {
      if (o.id == id) return o.label;
    }
    return null;
  }

  /// Sonraki soru; son soruda bitişi (son cevapla arka planda başladı) bekleyip sonucu gösterir. Bitiş hata verirse aynı
  /// düğme yeniden dener (sunucu aynı oturumu ikinci kez saymaz, aynı token aynı sonucu döner).
  Future<void> next() async {
    if (!answered || _completing) return;
    if (!isLast) {
      _index++;
      _resetQuestion();
      notify();
      return;
    }
    await _finish();
  }

  /// Cevap 503 `yarisma_kapali` aldıktan sonra yarışmayı bitirir: sunucu cevapsız soruları yanlış sayar, eşik
  /// geçildiyse puan yazılır.
  Future<void> finishNow() async {
    if (!canFinishEarly || _completing || _submitting) return;
    await _finish();
  }

  Future<void> _finish() async {
    final z = quiz;
    if (z == null) return;
    _completing = true;
    notify();
    final r = await _complete(z.id);
    if (isDisposed) return;
    _completing = false;
    switch (r) {
      case Success(:final data):
        _summary = data;
        _finished = true;
      case Failure(:final error) when _lost(error):
        _sessionLost = error;
      case Failure(:final error):
        _error = error;
    }
    notify();
  }

  /// `yarisma/tamamla` (süren istek paylaşılır). Başarıda görev listesi ve bakiye sessizce yenilenir (puan ve dönem
  /// hakkı değişti; ekran kapanmış olsa da). Başarısızsa sonraki çağrı yeniden gönderir.
  Future<ApiResult<QuizResult>> _complete(String id) => _completion ??= () async {
    final attempt = _attempt;
    final r = await _repo.complete(id);
    // Yarışma bu arada yeniden başlatıldıysa yalnız olay bildirilir; yeni denemenin durumu değişmez.
    final current = attempt == _attempt;
    if (r is Success<QuizResult>) {
      if (!current || !_completed) BuanTaskEvents.changed();
      if (current) _completed = true;
    } else if (current) {
      _completion = null;
    }
    return r;
  }();

  bool get _allAnswered => total > 0 && _index >= total - 1 && answered;

  void clearError() => _error = null;

  /// Son soru cevaplandıktan sonra ekran "Sonuçları gör"e basılmadan kapanırsa (kapat, geri hareketi) bitiş yine
  /// gönderilir: puan yalnız `yarisma/tamamla`'da yazılır; yeniden açılan yarışma yeni oturum açar ve eskisini
  /// geçersiz kılar. Süren bitiş isteği kendi sonucunu bildirir.
  @override
  void dispose() {
    final z = quiz;
    if (z != null && !_finished && !_completed && _completion == null && _sessionLost == null && _allAnswered) {
      unawaited(_complete(z.id));
    }
    super.dispose();
  }
}
