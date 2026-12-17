import 'dart:math' as math;

import '../../../../core/utils/day_key.dart' show dayNumberOf;
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../view_model/daily_game_view_model.dart';
import '../data/landmarks.dart';

/// Seçimden sonra kısa süre gösterilen durum.
enum OlderPhase { asking, correct, wrong }

/// Hangisi Daha Eski?: günün sırasıyla dizilmiş Bursa yapılarından iki kart. Üstteki kartın yılı bilinir, alttakinin
/// gizli; kişi eskisini seçer. Doğruysa seri uzar ve alttaki kart üste geçer; ilk yanlışta günün oyunu biter, kartlar
/// bitince de kusursuz biter. Herkese aynı gün aynı sıra; en iyi seri günlerden bağımsız cihazda saklanır.
///
/// "Doğru" şartı panelden ([threshold], en az seri; verilmezse varsayılan 5): Günün Turu'ndaki doğru/kaçtı ve sonuç
/// ekranının kutlaması buna göre.
class OlderViewModel extends DailyGameViewModel {
  OlderViewModel(
    super.repo,
    super.store, {
    super.clock,
    this.revealDelay = const Duration(milliseconds: 1300),
    List<Landmark>? landmarks,
    int? threshold,
  }) : assert(landmarks == null || landmarks.length >= 2, 'En az iki kart gerekir.'),
       _all = landmarks ?? Landmarks.all,
       threshold = GameThreshold.defaults[GameIds.older]!.clamp(threshold),
       super(gameId: GameIds.older, storagePrefix: storagePrefixValue) {
    _best = int.tryParse(store.readString(bestKey) ?? '') ?? 0;
    startDay();
  }

  static const storagePrefixValue = 'user.game.older.';

  /// Günlerden bağımsız en iyi seri (gün kaydı gibi `user.` önekli: çıkışta silinir).
  static const bestKey = 'user.game.older.best';

  /// Seçimden sonra sonucun (doğru / yanlış, gizli yıl) ekranda kaldığı süre. Ekranda gizli yıl ~0,75 sn'de dönüp
  /// sayarak açılır ve renk gelir; kalan ~0,55 sn sonuç okunur, sonra çift kayar.
  final Duration revealDelay;
  final List<Landmark> _all;

  /// Panelin şartı: en az kaç seri (sınırlara kırpılmış).
  final int threshold;

  List<Landmark> _sequence = const [];
  int _index = 0;
  int _streak = 0;
  int _best = 0;
  bool _over = false;
  OlderPhase _phase = OlderPhase.asking;
  Landmark? _picked;
  DateTime? _startedAt;
  int? _durationMs;

  /// Günün kart sırası.
  List<Landmark> get sequence => _sequence;

  /// Yılı bilinen (üstteki) kart. Oyun bitince son sorunun üstteki kartı.
  Landmark get known => _sequence[_index];

  /// Yılı gizli (alttaki) kart. Oyun bitince son sorunun alttaki kartı.
  Landmark get challenger => _sequence[_index + 1];

  /// Gösterilen iki karttan eskisi (doğru cevap).
  Landmark get olderCard => known.year < challenger.year ? known : challenger;

  int get streak => _streak;
  int get best => math.max(_best, _streak);
  OlderPhase get phase => _phase;

  /// Sonucu gösterilen seçim (gösterim bitince null).
  Landmark? get picked => _picked;

  /// Oyunun sürdüğü süre (ilk kartların göründüğü andan bitişe); bitmemiş günde sıfır. Sonuç ekranının istatistiği.
  Duration get elapsed => Duration(milliseconds: _durationMs ?? 0);

  /// Günün bütün kartları bilindi.
  bool get perfect => _streak >= _sequence.length - 1;

  /// "Doğru" için gereken seri: panelin şartı; günün kartları daha azına yetiyorsa hepsini bilmek ([perfect]).
  int get goal => math.min(threshold, math.max(1, _sequence.length - 1));

  /// Seri şartı tuttu: Günün Turu'nda doğru, sonuç ekranında kutlama.
  bool get success => _streak >= goal;

  /// Seçimin sonucu gösteriliyor (oyun bitmiş olsa da sonuç ekranına gösterim bitince geçilir).
  bool get revealing => _phase != OlderPhase.asking;

  @override
  bool get finished => _over;

  /// Günün sırası: gün tohumlu karıştırma (herkese aynı gün aynı sıra), sonra yılları ±5'ten yakın iki kart yan yana
  /// gelmesin diye [Landmarks.spaced] ile aralıklanır (tahmine kalan çift olmaz).
  static List<Landmark> dailyOrder(int dayNumber, List<Landmark> all) =>
      Landmarks.spaced([...all]..shuffle(math.Random(dayNumber * 4099 + 11)));

  @override
  void resetDay() {
    _sequence = dailyOrder(dayNumberOf(now), _all);
    _index = 0;
    _streak = 0;
    _over = false;
    _phase = OlderPhase.asking;
    _picked = null;
    // Süre ilk kartların göründüğü andan sayılır (kayıt varsa oradan okunur).
    _startedAt = now;
    _durationMs = null;
  }

  @override
  void restore(Map<String, dynamic> json) {
    final lastIndex = _sequence.length - 1;
    // Seri kaç kartın bilindiğidir: sıradaki soru [streak]. karttan başlar. Bitmiş günde (yanlış ya da kusursuz)
    // son sorunun kartları kalır: yanlışta seri ilerlemediği için yine [streak], kusursuzda son iki kart.
    if (json['streak'] case final int s when s >= 0) {
      _streak = math.min(s, lastIndex);
      _index = math.min(_streak, lastIndex - 1);
    }
    _over = json['over'] == true || _streak >= lastIndex;
    if (json['startedAt'] case final int s) _startedAt = DateTime.fromMillisecondsSinceEpoch(s);
    if (json['durationMs'] case final int d) _durationMs = d;
  }

  @override
  Map<String, dynamic> toJson() => {
    'v': 1,
    'streak': _streak,
    'over': _over,
    if (_startedAt case final s?) 'startedAt': s.millisecondsSinceEpoch,
    'durationMs': ?_durationMs,
  };

  @override
  GameFinish summary() => GameFinish(
    sessionId: 'older-$day',
    durationMs: _durationMs ?? 0,
    moves: _streak + (perfect ? 0 : 1),
    score: _streak,
    success: success,
    summary: 'Hangisi Daha Eski? · $_streak seri',
    // Her gün yeni sıra: ezberle kolaylaşmaz (tekrar koruması yok; çeşitlilik yapı havuzundan).
    contentKey: null,
  );

  /// Kişi [choice] kartını daha eski diye seçti. Gösterim ya da bitmiş gün sırasında yok sayılır.
  ///
  /// Durum (seri, en iyi seri, bitti) gösterimden önce kaydedilir: gösterim sırasında uygulama kapanırsa gün kaldığı
  /// yerden, bittiyse bitmiş olarak açılır ve sonuç yeniden gönderilir. Son seçimde sonuç da gösterim beklenmeden
  /// gönderilir: ekran bu sırada kapansa da puan isteği ve günlük seri gider. Gösterim bitince doğruysa alttaki kart
  /// üste geçer; bitmişse ekran sonuç ekranına geçer.
  Future<void> pick(Landmark choice) async {
    if (_over || revealing) return;
    final a = known;
    final b = challenger;
    if (choice.id != a.id && choice.id != b.id) return;
    final correct = choice.id == olderCard.id;
    _picked = choice;
    _phase = correct ? OlderPhase.correct : OlderPhase.wrong;
    if (correct) _streak++;
    final last = !correct || _index + 2 >= _sequence.length;
    if (last) {
      _over = true;
      _durationMs = now.difference(_startedAt ?? now).inMilliseconds;
    }
    final day = this.day;
    notify();
    final saving = last ? complete() : save();
    if (_streak > _best) {
      _best = _streak;
      await store.writeString(bestKey, '$_best');
    }
    await Future<void>.delayed(revealDelay);
    if (!isDisposed && day == this.day) {
      _phase = OlderPhase.asking;
      _picked = null;
      if (!last) _index++;
      notify();
    }
    await saving;
  }
}
