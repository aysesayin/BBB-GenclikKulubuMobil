import 'dart:async';

import '../../core/base/base_view_model.dart';
import '../../core/base/view_state.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../data/models/services/registration_status.dart';

/// Sunucunun sepet reddi: kayıt kapalı (`ayrinti` = kod) ya da davetli program.
const registrationClosedCode = 'program.kayit_kapali';
const registrationInvitedCode = 'program.davetli';

/// 422 `program.kayit_kapali` / `program.davetli` → güncel kayıt kodu; başka hata null.
RegistrationCode? registrationCodeOf(AppException? e) => switch (e?.code) {
  registrationInvitedCode => RegistrationCode.invited,
  registrationClosedCode => switch (e?.extras['ayrinti']?.toString().toUpperCase()) {
    'HENUZ_BASLAMADI' => RegistrationCode.notYetOpen,
    'SATIS_BITTI' => RegistrationCode.salesEnded,
    'PROGRAM_BASLADI' => RegistrationCode.programStarted,
    'DAVETLI' => RegistrationCode.invited,
    _ => RegistrationCode.closed,
  },
  _ => null,
};

/// Geri sayımlı kayıt bilgisi gösteren ekranların ViewModel kısmı: sıfırda yeniden çekme ve "Yenile".
mixin RegistrationWatch<T> on LoadableViewModel<T> {
  RegistrationRefresher<T> get registrationRefresher;

  /// Denemeler tükendi: "Kayıtlar açılmış olabilir: sayfayı yenile".
  bool get registrationExhausted => registrationRefresher.exhausted;

  /// Açılış sayacı sıfırlandı: veri yeniden çekilir (ekran baştan yüklenmez). Kayıt açıldıysa true.
  Future<bool> registrationTick() async {
    final data = await registrationRefresher.onZero();
    if (isDisposed) return false;
    if (data == null) {
      notify();
      return false;
    }
    state = ViewSuccess(data);
    return registrationRefresher.statusOf(data)?.code != RegistrationCode.notYetOpen;
  }

  /// "Yenile": denemeler sıfırlanır, ekran verisi yeniden yüklenir.
  Future<void> refreshRegistration() {
    registrationRefresher.reset();
    return load();
  }
}

/// Geri sayım sıfırlanınca programı yeniden çeker (`docs/entegrasyon/mobil-program-kayit.md` §3): kod artık
/// HENUZ_BASLAMADI değilse yeni veri döner; hâlâ öyleyse dönen kalanla (en az [minWait]) yeniden sayılır. Durum işi
/// dakikalıktır, bu yüzden açılışta birkaç tur normaldir; [maxRounds] turdan sonra [exhausted] olur ("sayfayı yenile").
/// İstek düşerse [retryDelay] arayla [retries] kez yeniden dener, yine olmazsa [exhausted].
class RegistrationRefresher<T> {
  RegistrationRefresher({
    required this.fetch,
    required this.statusOf,
    required this.withStatus,
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
    this.maxRounds = 20,
    this.retries = 5,
    this.retryDelay = const Duration(seconds: 3),
    this.minWait = const Duration(seconds: 3),
  }) : _now = now ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed;

  final Future<ApiResult<T>> Function() fetch;
  final RegistrationStatus? Function(T) statusOf;
  final T Function(T, RegistrationStatus) withStatus;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;
  final int maxRounds, retries;
  final Duration retryDelay, minWait;

  int _rounds = 0;
  bool _busy = false;
  bool _exhausted = false;

  /// Denemeler tükendi: ekran "Kayıtlar açılmış olabilir: sayfayı yenile" gösterir.
  bool get exhausted => _exhausted;

  /// Elle yenilemede (ekran baştan yüklendi) sayaç sıfırlanır.
  void reset() {
    _rounds = 0;
    _exhausted = false;
  }

  /// Sıfır anında çağrılır; yeni veri ya da (tükendi / zaten çalışıyor) null döner.
  Future<T?> onZero() async {
    if (_busy || _exhausted) return null;
    if (_rounds >= maxRounds) {
      _exhausted = true;
      return null;
    }
    _busy = true;
    _rounds++;
    try {
      for (var attempt = 0; attempt <= retries; attempt++) {
        if (attempt > 0) await _delay(retryDelay);
        if (await fetch() case Success(:final data)) return _recount(data);
      }
      _exhausted = true;
      return null;
    } finally {
      _busy = false;
    }
  }

  T _recount(T data) {
    final s = statusOf(data);
    final opens = s?.opensAt;
    if (s == null || s.code != RegistrationCode.notYetOpen || opens == null) return data;
    final earliest = _now().add(minWait);
    return opens.isBefore(earliest) ? withStatus(data, s.copyWith(opensAt: earliest)) : data;
  }
}
