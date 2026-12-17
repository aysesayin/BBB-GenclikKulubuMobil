import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/utils/day_key.dart' show dayNumberOf;
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../view_model/daily_game_view_model.dart';
import '../data/hunt_generator.dart';
import '../data/hunt_puzzle.dart';
import '../data/hunt_themes.dart';

/// Seçimin sonucu.
enum HuntPick {
  /// Listedeki bir kelime bulundu.
  found,

  /// Kelime zaten bulunmuştu.
  already,

  /// Düz çizgi ama listede böyle bir kelime yok.
  wrong,

  /// Düz çizgi değil ya da oyun bitti: yok sayıldı.
  invalid,
}

/// Kelime Avı: günün temasındaki 7 kelime 8×8 harf ızgarasında saklı; kişi ilk harften son harfe düz çizgi çekerek
/// (ya da ilk ve son harfe dokunarak) bulur. Herkese aynı gün aynı bulmaca ([HuntGenerator]). Bulunan kelimeler, ipucu
/// sayısı ve geçen süre günlük kaydedilir; hepsi bulununca gün biter, sonuç bir kez gönderilir (Günün Turu adımı).
///
/// Süre ekran açıkken işler: uygulama arka plana geçince ya da "Nasıl oynanır?" açıkken [pause], dönünce [resume].
///
/// "Doğru" şartı panelden (karar 17 Ara, [GameThreshold]): en çok [threshold] ipucu. Oyun aynı oynanır (ipucu sınırsız);
/// şart yalnız turdaki doğru/kaçtı'yı ([success]) belirler.
class WordSearchViewModel extends DailyGameViewModel {
  WordSearchViewModel(
    super.repo,
    super.store, {
    super.clock,
    required String language,
    this.hintDuration = const Duration(seconds: 3),
    int? threshold,
  }) : _language = HuntThemes.languageOf(language),
       _preferredThreshold = _rule.clamp(threshold),
       super(gameId: GameIds.wordSearch, storagePrefix: storagePrefixValue) {
    startDay();
  }

  static const storagePrefixValue = 'user.game.wordsearch.';

  static final _rule = GameThreshold.defaults[GameIds.wordSearch]!;

  /// İpucunun (kelimenin ilk harfi) vurgulu kaldığı süre.
  final Duration hintDuration;

  /// Arayüz dili: yeni günün bulmacası bu dilde kurulur. Başlamış gün kaydındaki dille sürer.
  final String _language;

  /// Paneldeki eşik (yeni gün bununla başlar).
  final int _preferredThreshold;

  late HuntPuzzle _puzzle;
  final List<String> _found = [];
  int _hints = 0;
  int _misses = 0;
  late int _threshold;
  bool _over = false;
  int _baseMs = 0;
  DateTime? _runningSince;
  HuntCell? _anchor;
  HuntPlacement? _hint;
  int _hintSerial = 0;
  Future<void>? _pending;

  HuntPuzzle get puzzle => _puzzle;
  HuntTheme get theme => _puzzle.theme;
  List<HuntPlacement> get placements => _puzzle.placements;
  int get total => placements.length;
  int get foundCount => _found.length;

  /// Bulunma sırasıyla kelimeler.
  List<String> get found => List.unmodifiable(_found);
  bool isFound(HuntPlacement p) => _found.contains(p.word);

  int get hints => _hints;
  int get misses => _misses;

  /// Tur için "doğru" şartı: en çok kaç ipucu. Başlanmış gün kayıttaki eşikle sürer (panel arada değişse de gönderilen
  /// sonuç ile ekrandaki not çelişmesin).
  int get threshold => _threshold;

  /// Tur için daha kaç ipucu alınabilir (şart aşıldıysa 0).
  int get safeHintsLeft => (_threshold - _hints).clamp(0, _threshold);

  /// Turda "doğru": tüm kelimeler bulundu ve en çok [threshold] ipucuyla.
  bool get success => _over && _hints <= _threshold;

  /// Bulmaca bitti ama ipucu şartı tutmadı: oyun kutlanır, sonuç ekranı nedenini nazikçe söyler.
  bool get missedThreshold => _over && !success;

  /// Tekrar koruması anahtarı ([GameFinish.contentKey]): ızgaradaki kelimeler, sıralı, `|` ile (kendi dilinde).
  String get contentKey => ([for (final p in placements) p.word]..sort()).join('|');

  /// "İlk harfe dokun, son harfe dokun" seçiminde ilk harf.
  HuntCell? get anchor => _anchor;

  /// Vurgulanan ipucu: kelimenin ilk harfi (süre dolunca null).
  HuntCell? get hintCell => _hint?.start;

  /// Her ipucunda artar (ekran vurguyu yeniden başlatır).
  int get hintSerial => _hintSerial;

  /// Oyunda geçen süre: ekran açık ve oyun sürerken işler; bitince sabit.
  Duration get elapsed {
    final since = _runningSince;
    final running = since == null ? 0 : now.difference(since).inMilliseconds.clamp(0, 1 << 31);
    return Duration(milliseconds: _baseMs + running);
  }

  /// Süre işliyor mu (ekrandaki sayaç buna bakar).
  bool get running => _runningSince != null;

  /// Bekleyen kayıt / gönderim (testler bekler).
  @visibleForTesting
  Future<void> get settled => _pending ?? Future<void>.value();

  @override
  bool get finished => _over;

  @override
  void resetDay() {
    _puzzle = HuntGenerator.forDay(dayNumberOf(now), _language);
    _found.clear();
    _hints = 0;
    _misses = 0;
    _threshold = _preferredThreshold;
    _over = false;
    _baseMs = 0;
    _runningSince = now;
    _anchor = null;
    _hint = null;
  }

  @override
  void restore(Map<String, dynamic> json) {
    // Kayıt başka dilde: kelime bulunduysa ya da ipucu alındıysa gün o dilde sürer; ilerleme yoksa bugünün bulmacası
    // arayüz dilinde baştan başlar (yalnız açıp çıkmak dili kilitlemesin).
    if (json['lang'] case final String lang when HuntThemes.languageOf(lang) != _puzzle.language) {
      final progress =
          (json['found'] is List && (json['found'] as List).isNotEmpty) || (json['hints'] is int && json['hints'] != 0);
      if (!progress) return;
      _puzzle = HuntGenerator.forDay(dayNumberOf(now), lang);
    }
    final words = {for (final p in placements) p.word};
    if (json['found'] case final List<dynamic> xs) {
      for (final x in xs) {
        if (x is String && words.contains(x) && !_found.contains(x)) _found.add(x);
      }
    }
    if (json['hints'] case final int h when h >= 0) _hints = h;
    if (json['misses'] case final int m when m >= 0) _misses = m;
    if (json['elapsedMs'] case final int e when e >= 0) _baseMs = e;
    // Başlanmış gün (kelime bulundu, ipucu alındı ya da yanlış seçim yapıldı) başladığı eşikle sürer; yalnız açılıp
    // kapanan günde ya da eski kayıtta bugünkü eşik.
    final started = _found.isNotEmpty || _hints > 0 || _misses > 0;
    if (json['threshold'] case final int t when started) _threshold = _rule.clamp(t);
    _over = _found.length == total;
    if (_over) _runningSince = null;
  }

  @override
  Map<String, dynamic> toJson() => {
    'v': 1,
    'lang': _puzzle.language,
    'found': [..._found],
    'hints': _hints,
    'misses': _misses,
    'elapsedMs': elapsed.inMilliseconds,
    'threshold': _threshold,
  };

  @override
  GameFinish summary() {
    final secs = elapsed.inSeconds;
    final time = '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
    return GameFinish(
      sessionId: 'wordsearch-$day',
      durationMs: elapsed.inMilliseconds,
      moves: _found.length + _misses,
      score: _found.length,
      success: success,
      summary: 'Kelime Avı · ${theme.name} · $time · $_hints ipucu',
      contentKey: contentKey,
    );
  }

  /// [a]'dan [b]'ye seçim (sürükleme ya da iki dokunuş). Sonuç hemen döner; kayıt / gönderim arkada sürer.
  HuntPick select(HuntCell a, HuntCell b) {
    if (_over || !HuntPuzzle.isLine(a, b) || !_puzzle.contains(a) || !_puzzle.contains(b)) return HuntPick.invalid;
    _anchor = null;
    for (final p in placements) {
      if (!p.matches(a, b)) continue;
      if (isFound(p)) {
        notify();
        return HuntPick.already;
      }
      _found.add(p.word);
      if (_hint == p) _hint = null;
      if (_found.length == total) {
        _baseMs = elapsed.inMilliseconds;
        _runningSince = null;
        _over = true;
        _pending = complete();
      } else {
        _pending = save();
      }
      notify();
      return HuntPick.found;
    }
    _misses++;
    _pending = save();
    notify();
    return HuntPick.wrong;
  }

  /// Dokunarak seçim: ilk dokunuş başlangıcı seçer, aynı hücreye ikinci dokunuş bırakır, düz çizgideki hücre seçimi
  /// tamamlar ([select] sonucu döner); çizgide olmayan hücre yeni başlangıç olur. Seçim tamamlanmadıysa null.
  HuntPick? tapCell(HuntCell c) {
    if (_over || !_puzzle.contains(c)) return null;
    final a = _anchor;
    if (a != null && a != c && HuntPuzzle.isLine(a, c)) return select(a, c);
    _anchor = a == c ? null : c;
    notify();
    return null;
  }

  void clearAnchor() {
    if (_anchor == null) return;
    _anchor = null;
    notify();
  }

  /// İpucu: bulunmamış bir kelimenin ilk harfi [hintDuration] boyunca vurgulanır (her ipucunda sıradaki kelime).
  /// Vurgulanan kelime döner (oyun bittiyse null).
  HuntPlacement? hint() {
    if (_over) return null;
    final open = [
      for (final p in placements)
        if (!isFound(p)) p,
    ];
    final target = open[_hints % open.length];
    _hints++;
    _hint = target;
    final serial = ++_hintSerial;
    _pending = save();
    notify();
    unawaited(
      Future<void>.delayed(hintDuration, () {
        if (isDisposed || serial != _hintSerial) return;
        _hint = null;
        notify();
      }),
    );
    return target;
  }

  /// Süreyi durdurur (uygulama arka planda, yardım sayfası açık) ve kaydeder.
  void pause() {
    if (_runningSince == null) return;
    _baseMs = elapsed.inMilliseconds;
    _runningSince = null;
    _pending = save();
  }

  /// Süreyi yeniden başlatır (oyun bitmediyse).
  void resume() {
    if (_over || _runningSince != null) return;
    _runningSince = now;
    notify();
  }

  @override
  void dispose() {
    pause();
    super.dispose();
  }
}
