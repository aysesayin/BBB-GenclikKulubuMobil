import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/games_repository.dart';
import '../data/word_list.dart';
import '../data/word_rules.dart';

/// Ekranda gösterilecek kısa uyarı (bir sonraki tuşla kalkar).
enum WordNotice { tooShort }

enum WordStatus { playing, won, lost }

/// "Günün Kelimesi": herkese aynı gün aynı 5 harfli kelime, 6 tahmin (Kolay Mod'da 8).
/// İlerleme cihazda oturuma (`user.`) ve güne özgü anahtarla saklanır; biten gün yeniden oynanmaz. Puan sunucuda (BU'AN görevinde)
/// belirlenir; istemci yalnız sonucu bildirir ve yanıtı da günün kaydına yazar ki tekrar gönderilmesin.
///
/// "Doğru" şartı panelden (karar 17 Ara, [GameThreshold]): kelime en çok [threshold] tahminde bulunmalı. Oyun yine
/// [maxGuesses] hakla oynanır (Kolay Mod 8); eşikten sonra bulunan kelime oyunda "buldun" der ama turda "kaçtı" sayılır
/// ([success] false, [missedThreshold] true).
class DailyWordViewModel extends BaseViewModel {
  DailyWordViewModel(
    this._repo,
    this._store, {
    int maxGuesses = WordRules.maxGuesses,
    int? threshold,
    this.gameId = GameIds.dailyWord,
    DateTime Function()? clock,
    this.answers = DailyWordList.answers,
  }) : _preferredMax = maxGuesses,
       _preferredThreshold = _rule.clamp(threshold),
       _clock = clock ?? DateTime.now {
    _loadDay();
  }

  static final _rule = GameThreshold.defaults[GameIds.dailyWord]!;

  /// `user.` önekli: çıkışta ve hesap değişiminde ([CacheStore.clearApiCache]) silinir, başka kullanıcıya geçmez.
  static const storagePrefix = 'user.game.dailyWord.';

  final GamesRepository _repo;
  final CacheStore _store;
  final String gameId;
  final List<String> answers;
  final DateTime Function() _clock;
  final int _preferredMax;
  final int _preferredThreshold;

  late String _day;
  late String _answer;
  late int _max;
  late int _threshold;
  final List<String> _guesses = [];
  String _current = '';
  DateTime? _startedAt;
  int? _durationMs;
  WordNotice? _notice;
  bool _submitting = false;
  bool _submitFailed = false;
  GameScoreResult? _result;
  bool _finishedNow = false;
  // Satır başına reddedilen giriş sayısı (eksik harf): yalnız o satır sallansın. Saklanmaz.
  final Map<int, int> _rejects = {};

  String get day => _day;
  String get answer => _answer;
  int get maxGuesses => _max;
  List<String> get guesses => List.unmodifiable(_guesses);
  String get current => _current;
  WordNotice? get notice => _notice;
  bool get submitting => _submitting;
  bool get submitFailed => _submitFailed;
  GameScoreResult? get result => _result;

  /// Oyunun süresi (ilk harften bitişe); bitmemiş ya da eski kayıtta null.
  int? get durationMs => _durationMs;

  /// [row]. satırda (0'dan) eksik harfle Gir'e kaç kez basıldı: satırın sallanma tetiği.
  int rejectsOn(int row) => _rejects[row] ?? 0;

  /// Bu oturumda bitti (kutlama yalnız o an oynar; ertesi açılışta tekrar etmez).
  bool get finishedNow => _finishedNow;

  WordStatus get status {
    if (_guesses.isNotEmpty && _guesses.last == _answer) return WordStatus.won;
    if (_guesses.length >= _max) return WordStatus.lost;
    return WordStatus.playing;
  }

  bool get finished => status != WordStatus.playing;
  int get guessesLeft => _max - _guesses.length;

  /// Tur için "doğru" şartı: en çok kaç tahminde bulunmalı. Başlanmış gün başladığı eşikle sürer (panel arada değişse
  /// de gönderilen sonuç ile ekrandaki not çelişmesin).
  int get threshold => _threshold;

  /// Turda "doğru": kelime bulundu ve en çok [threshold] tahminde.
  bool get success => status == WordStatus.won && _guesses.length <= _threshold;

  /// Kelime bulundu ama eşikten sonra: oyun kutlanır, sonuç ekranı nedenini nazikçe söyler.
  bool get missedThreshold => status == WordStatus.won && !success;

  /// Oyun sürüyor ve tur için hak kalmadı (bulunsa da "kaçtı" sayılacak): oyun ekranındaki bilgi satırı.
  bool get overThreshold => !finished && _guesses.length >= _threshold;

  /// Tekrar koruması anahtarı ([GameFinish.contentKey]): günün cevabı (büyük harf).
  String get contentKey => _answer;
  String get sessionId => 'word-$_day';
  DateTime get now => _clock();
  /// Kayıtlı günün ertesi gece yarısı: geri sayım sıfıra iner, sonra [checkDay] yeni güne geçer.
  DateTime get nextWordTime => nextWordAt(DateTime.parse(_day));

  List<LetterState> evaluationOf(int row) => evaluateGuess(_guesses[row], _answer);

  /// Klavye renkleri: her harfin bugüne dek öğrenilen en iyi durumu.
  Map<String, LetterState> get keyStates => keyStatesOf(_guesses.length);

  /// İlk [rows] tahminden öğrenilen klavye renkleri (son tahmin açılırken klavye o bitince renklensin diye).
  Map<String, LetterState> keyStatesOf(int rows) {
    final out = <String, LetterState>{};
    for (final g in _guesses.take(rows)) {
      final ev = evaluateGuess(g, _answer);
      final letters = g.split('');
      for (var i = 0; i < letters.length; i++) {
        final prev = out[letters[i]];
        if (prev == null || ev[i].index > prev.index) out[letters[i]] = ev[i];
      }
    }
    return out;
  }

  /// Harf içermeyen renk ızgarası (paylaşım için): 🟩 isabet, 🟨 var, ⬛ yok.
  String get shareGrid => [
    for (var r = 0; r < _guesses.length; r++)
      evaluationOf(r).map((s) => switch (s) {
        LetterState.hit => '🟩',
        LetterState.present => '🟨',
        LetterState.absent => '⬛',
      }).join(),
  ].join('\n');

  /// Paylaşımdaki skor: `3/6` ya da bulunamadıysa `X/6`.
  String get scoreText => '${status == WordStatus.won ? _guesses.length : 'X'}/$_max';

  String get _key => '$storagePrefix$_day';

  void _loadDay() {
    final today = _clock();
    _day = dayKeyOf(today);
    _answer = dailyAnswer(today, answers: answers);
    _max = _preferredMax;
    _threshold = _preferredThreshold;
    _guesses.clear();
    _current = '';
    _startedAt = null;
    _durationMs = null;
    _notice = null;
    _submitting = false;
    _submitFailed = false;
    _result = null;
    _finishedNow = false;
    _rejects.clear();
    _restore();
    // Bir önceki günün kaydı artık gerekmez.
    _store.remove('$storagePrefix${dayKeyOf(DateTime(today.year, today.month, today.day - 1))}');
    // Bitmiş ama gönderimi tamamlanmamış gün (uygulama gönderim sırasında kapandı) → aynı oturum kimliğiyle yeniden gönder.
    if (finished && _result == null) _submit();
  }

  void _restore() {
    final j = _store.readJson(_key);
    if (j == null) return;
    final list = j['guesses'];
    if (list is! List) return;
    final saved = [
      for (final g in list)
        if (g is String && g.length == WordRules.length) g,
    ];
    if (saved.isEmpty) return;
    final max = j['max'];
    // Başlanmış oyun, başladığı hak sayısıyla sürer (Kolay Mod arada değişse bile).
    if (max is int && max >= saved.length && max > 0) _max = max;
    // Eşik de başladığı gibi sürer (eski kayıtta yok: bugünkü eşik).
    if (j['threshold'] case final int t) _threshold = _rule.clamp(t);
    // Cevap da: uygulama gün içinde güncellenip kelime listesi değişse de başlanmış gün kendi kelimesiyle sürer (tahminler
    // yeni kelimeye göre yanlış renklenmez, bitmiş gün yeniden açılmaz). Eski kayıtta yok: bugünün kelimesi.
    if (j['answer'] case final String a when a.length == WordRules.length) _answer = a;
    _guesses.addAll(saved.take(_max));
    final started = j['startedAt'];
    if (started is int) _startedAt = DateTime.fromMillisecondsSinceEpoch(started);
    final dur = j['durationMs'];
    if (dur is int) _durationMs = dur;
    final res = j['result'];
    if (res is Map) {
      try {
        _result = GameScoreResult.fromJson(res.cast<String, dynamic>());
      } on Object {
        _result = null;
      }
      // "Giriş gerekli" kesin sonuç değil: girişten sonra yeniden gönderilsin.
      if (_result?.signInRequired ?? false) _result = null;
    }
  }

  Future<void> _save() => _store.writeJson(_key, {
    'v': 1,
    'guesses': _guesses,
    'max': _max,
    'threshold': _threshold,
    'answer': _answer,
    if (_startedAt case final s?) 'startedAt': s.millisecondsSinceEpoch,
    'durationMs': ?_durationMs,
    if (_result case final r? when !r.signInRequired) 'result': r.toJson(),
  });

  /// Gün değiştiyse (ekran gece yarısı açık kaldı) yeni kelimeye geçer.
  void checkDay() {
    if (dayKeyOf(_clock()) == _day) return;
    _loadDay();
    notify();
  }

  void type(String letter) {
    if (finished) return;
    final ch = trUpper(letter);
    if (!isTurkishLetter(ch) || _current.length >= WordRules.length) return;
    _startedAt ??= _clock();
    _current += ch;
    _notice = null;
    notify();
  }

  void backspace() {
    if (finished || _current.isEmpty) return;
    _current = _current.substring(0, _current.length - 1);
    _notice = null;
    notify();
  }

  /// Tahmini gönderir. Geçersizse uyarı verip false döner.
  Future<bool> enter() async {
    if (finished) return false;
    if (_current.length != WordRules.length) {
      _notice = WordNotice.tooShort;
      _rejects.update(_guesses.length, (n) => n + 1, ifAbsent: () => 1);
      notify();
      return false;
    }
    _guesses.add(_current);
    _current = '';
    _notice = null;
    _startedAt ??= _clock();
    if (finished) {
      _durationMs = _clock().difference(_startedAt!).inMilliseconds;
      _finishedNow = true;
    }
    await _save();
    notify();
    if (finished) await _submit();
    return true;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    _submitting = true;
    _submitFailed = false;
    notify();
    final n = _guesses.length;
    // Yanıt gelmeden gece yarısı geçip [checkDay] yeni güne geçtiyse dünün sonucu bugünün durumuna ve kaydına yazılmaz.
    final day = _day;
    final r = await _repo.finish(
      gameId,
      GameFinish(
        sessionId: sessionId,
        durationMs: _durationMs ?? 0,
        moves: n,
        score: n,
        success: success,
        summary: 'Günün Kelimesi · $scoreText',
        contentKey: contentKey,
      ),
    );
    if (isDisposed || day != _day) return;
    _submitting = false;
    switch (r) {
      case Success(:final data):
        _result = data;
        await _save();
      case Failure():
        _submitFailed = true;
    }
    notify();
  }

  Future<void> retrySubmit() async {
    // "Giriş gerekli" yanıtı da kesin değil: girişten sonra yeniden denenebilir.
    if (finished && (_result == null || _result!.signInRequired) && !_submitting) await _submit();
  }
}
