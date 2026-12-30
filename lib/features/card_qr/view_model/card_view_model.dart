import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/live_features.dart';
import '../../../core/theme/card_palette.dart';
import '../../../data/models/card/digital_card.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../../data/repositories/card_repository.dart';

/// D1 · Kartım: kart bilgisi + 30 sn'de bir yenilenen dinamik QR.
///
/// Çevrimdışıyken (token alınamazsa) güvenli depodaki son geçerli 4 haneli kod gösterilir.
/// Görünüm sekme görünür değilken [setActive] ile sayacı durdurur.
///
/// [buan] verilirse kart yüzündeki seviye rozeti `GET buan/seviye`'den okunur (site `GenclikKarti.vue`); verilmezse
/// (turnike ekranı) rozet istenmez.
class CardViewModel extends BaseViewModel {
  CardViewModel(this._repo, {DateTime Function()? clock, this.autoTick = true, BuanRepository? buan, ChildAccess Function()? childAccess})
    : _now = clock ?? DateTime.now,
      _buan = buan,
      _childAccess = childAccess ?? (() => ChildAccess.adult);

  final CardRepository _repo;
  final DateTime Function() _now;
  final BuanRepository? _buan;

  /// Oturumun çocuk erişimi: BUAN izni kapalıysa seviye istenmez (sunucu 403 döner).
  final ChildAccess Function() _childAccess;

  /// Testlerde false → zamanlayıcı yerine [tick] elle çağrılır.
  final bool autoTick;

  ViewState<DigitalCard> _card = const ViewIdle();
  ViewState<DigitalCard> get card => _card;

  /// Kart yüzündeki seviye rozeti: yalnız seviye adı (site gibi "Sv N" yok). Seviye tanımı yoksa (`seviyeler` boş),
  /// ad boşsa, okunamazsa ya da çocuğun BUAN izni kapalıysa null → rozet çizilmez (karar 0048).
  String? _levelName;
  String? get levelName => _levelName;

  /// Seçilen ama henüz hesaba yazılmamış renk.
  CardColor? _pendingColor;
  bool _savingColor = false;

  /// Yazılan renk sayısı: yazmadan önce başlamış profil okuması eski rengi geri getirmesin.
  int _colorWrites = 0;

  CardColor get _savedColor => _card.dataOrPrevious?.cardColor ?? CardColor.bursa;

  /// Kartın çizileceği renk: seçim anında (iyimser), yoksa hesaptaki.
  CardColor get color => _pendingColor ?? _savedColor;

  CardToken? _token;
  CardToken? get token => _token;
  DateTime? _tokenAt;

  bool _tokenLoading = false;
  bool get tokenLoading => _tokenLoading;

  /// Token alınamadı (ağ yok) → QR yerine son kod.
  bool _offline = false;
  bool get offline => _offline;
  String? _offlinePin;

  AppException? _tokenError;
  AppException? get tokenError => _tokenError;

  /// Kart kodu ucu canlıda kapalı (`kartim/kod` 404 → [UnavailableException]): sekme genel hata ekranını gösterir,
  /// kendiliğinden yeniden denemez ("Tekrar dene" ya da bir sonraki açılış).
  bool get unavailable => _tokenError?.code == UnavailableException.liveUnavailableCode;

  DateTime? _lastAttempt;
  Timer? _timer;
  bool _active = false;

  static const _retryEvery = Duration(seconds: 15);

  /// Ekranda gösterilecek 4 haneli kod (çevrimiçi token ya da çevrimdışı son kod).
  String? get pin => _token?.pin ?? _offlinePin;

  int get ttl => math.max(1, _token?.ttlSeconds ?? 30);

  int get secondsLeft {
    final at = _tokenAt;
    if (_token == null || at == null) return 0;
    return (ttl - _now().difference(at).inSeconds).clamp(0, ttl);
  }

  double get ringValue => _token == null ? 0 : secondsLeft / ttl;

  /// [secondsLeft]'in dinlenebilir hâli: Kartım'da yalnız sayaç satırı dinler, sayfa her saniye baştan kurulmaz.
  /// [tick] yine [notify] eder (turnike ekranı modelin tamamını dinliyor).
  final _countdown = ValueNotifier<int>(0);
  ValueListenable<int> get countdown => _countdown;

  /// Her bildirimde geri sayımı da eşitler (değer aynıysa sayaç satırı yeniden kurulmaz).
  @override
  void notify() {
    _syncCountdown();
    super.notify();
  }

  void _syncCountdown() {
    if (!isDisposed) _countdown.value = secondsLeft;
  }

  Future<void> load() async {
    _card = ViewLoading(previous: _card.dataOrNull);
    notify();
    await Future.wait([_loadCard(), refreshToken(), _loadLevel()]);
  }

  Future<void> refresh() => load();

  Future<void> _loadCard() async {
    final writes = _colorWrites;
    final r = await _repo.card();
    if (isDisposed) return;
    final keep = writes == _colorWrites ? null : _savedColor;
    _card = switch (r) {
      Success(:final data, :final fromCache) => ViewSuccess(keep == null ? data : data.copyWith(cardColor: keep), fromCache: fromCache),
      Failure(:final error, :final cached) => ViewError(error, cached: cached),
    };
    notify();
  }

  /// Kart rengini değiştirir: [color] hemen değişir, sonra hesaba yazılır; yazılamazsa eski renk döner ve hata verilir.
  /// Yazma sürerken yeni seçim gelirse istekler sırayla gider, son seçim kalır (onun hatasını ilk çağrı döndürür).
  Future<AppException?> setColor(CardColor value) async {
    if (value == color) return null;
    _pendingColor = value;
    notify();
    if (_savingColor) return null;
    _savingColor = true;
    AppException? error;
    while (_pendingColor != _savedColor) {
      final sent = _pendingColor!;
      final r = await _repo.setColor(sent);
      if (isDisposed) return r.errorOrNull;
      if (r case Failure(error: final e)) {
        if (_pendingColor != sent) continue;
        error = e;
        break;
      }
      _colorWrites++;
      _card = _withColor(_card, sent);
    }
    _pendingColor = null;
    _savingColor = false;
    notify();
    return error;
  }

  static ViewState<DigitalCard> _withColor(ViewState<DigitalCard> s, CardColor c) => switch (s) {
    ViewSuccess(:final data, :final fromCache) => ViewSuccess(data.copyWith(cardColor: c), fromCache: fromCache),
    ViewError(:final error, :final cached) => ViewError(error, cached: cached?.copyWith(cardColor: c)),
    ViewLoading(:final previous) => ViewLoading(previous: previous?.copyWith(cardColor: c)),
    _ => s,
  };

  Future<void> _loadLevel() async {
    final buan = _buan;
    final off = ApiConfig.isLive && !LiveFeatures.on(LiveDomain.buan);
    if (buan == null || off || !_childAccess().allows(ChildPermission.buan)) {
      _levelName = null;
      return;
    }
    final r = await buan.level();
    if (isDisposed) return;
    _levelName = switch (r) {
      Success(:final data) when data.tiers.isNotEmpty && data.name.trim().isNotEmpty => data.name.trim(),
      _ => null,
    };
    notify();
  }

  Future<void> refreshToken() async {
    if (_tokenLoading) return;
    _tokenLoading = true;
    _lastAttempt = _now();
    notify();
    final r = await _repo.token();
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _token = data;
        _tokenAt = _now();
        _offline = false;
        _offlinePin = null;
        _tokenError = null;
      case Failure(:final error):
        _token = null;
        _tokenAt = null;
        _tokenError = error;
        _offline = error is NetworkException;
        if (_offline) _offlinePin = await _repo.lastPin();
        if (unavailable) {
          _timer?.cancel();
          _timer = null;
        }
    }
    _tokenLoading = false;
    notify();
  }

  /// Sekme görünür/gizli. Gizliyken sayaç durur; geri gelince süresi dolduysa yenilenir.
  void setActive(bool value) {
    if (_active == value) return;
    _active = value;
    _timer?.cancel();
    _timer = null;
    if (!value || unavailable) return;
    _syncCountdown(); // gizliyken duran sayaç ilk tick'i beklemeden güncel süreyi göstersin
    if (autoTick) _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    if (_card is! ViewIdle && _token != null && secondsLeft <= 0) refreshToken();
  }

  bool get active => _active;

  @visibleForTesting
  void tick() {
    if (isDisposed || !_active || unavailable) return;
    if (!_tokenLoading) {
      final due = _token != null ? secondsLeft <= 0 : (_lastAttempt == null || _now().difference(_lastAttempt!) >= _retryEvery);
      if (due) {
        refreshToken();
        return;
      }
    }
    notify();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _countdown.dispose();
    super.dispose();
  }
}
