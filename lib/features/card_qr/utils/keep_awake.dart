import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'brightness_boost.dart';

/// Kod/QR gösterilirken ekranı "uyanık" tutar: parlaklık %100 ([BrightnessBoost]) + uyku kilidi (ekran kendiliğinden
/// kararıp kilitlenmez). Kilit uygulamanın kendi kanalıyla ([channel]) kurulur: Android `FLAG_KEEP_SCREEN_ON`
/// (MainActivity), iOS `isIdleTimerDisabled` (AppDelegate). `wakelock_plus` bu Dart SDK'sıyla `package_info_plus`
/// 10 ile çakıştığı için kullanılmadı. Kanal yoksa (web, test) kilit sessizce atlanır.
///
/// Parlaklık ve kilit pencere genelindedir; bu yüzden her ekran kendi [KeepAwake]'ini tutar ama hepsi ortak
/// [KeepAwakeController]'a tek bir pay olarak bağlanır (Kartım sekmesi gizlenince turnikenin açtığını kapatmaz).
class KeepAwake {
  KeepAwake({KeepAwakeController? controller}) : _c = controller ?? KeepAwakeController.shared;

  /// Yerel taraftaki ad ile aynı olmalı (MainActivity.kt, AppDelegate.swift).
  static const channel = MethodChannel('genclik/keep_awake');

  final KeepAwakeController _c;
  bool _held = false;
  bool get active => _held;

  /// Parlaklık artırıldıysa true (UI "Parlaklık %100" çipi). Aynı sahipten ikinci çağrı yeni pay almaz.
  /// Açma sürerken bu sahip kapattıysa false (çip yanlışlıkla yanmasın).
  Future<bool> enable() async {
    if (!_held) {
      _held = true;
      _c._count++;
    }
    final bright = await _c._apply();
    return bright && _held;
  }

  Future<void> disable() async {
    if (!_held) return;
    _held = false;
    _c._count--;
    await _c._apply();
  }
}

/// Ortak sayaç: pay sayısı sıfırdan büyükken açık, sıfıra inince bırakılır. Yerel çağrılar sırayla yürür; açma
/// sürerken gelen kapatma, açma bitince uygulanır (yarış ekranı %100'de bırakamaz).
class KeepAwakeController {
  KeepAwakeController({BrightnessBoost? boost}) : _boost = boost ?? BrightnessBoost();

  static final shared = KeepAwakeController();

  final BrightnessBoost _boost;
  int _count = 0;
  bool _on = false;
  bool _bright = false;
  Future<void> _queue = Future.value();

  /// Tutulan pay sayısı (test için).
  @visibleForTesting
  int get holders => _count;

  /// Sıradaki işler bitince istenen durumu (pay > 0) uygular; parlaklık açıksa true döner.
  Future<bool> _apply() async {
    final next = _queue.then((_) => _reconcile());
    _queue = next;
    await next;
    return _on && _bright;
  }

  Future<void> _reconcile() async {
    try {
      final want = _count > 0;
      if (want == _on) return;
      if (want) {
        _bright = await _boost.enable();
        await _setWakeLock(true);
        _on = true;
      } else {
        _on = false;
        _bright = false;
        await _setWakeLock(false);
        await _boost.restore();
      }
    } on Object catch (e) {
      // Sıra kırılmasın.
      if (kDebugMode) debugPrint('[keep-awake] $e');
    }
  }

  Future<void> _setWakeLock(bool on) async {
    if (kIsWeb) return;
    try {
      await KeepAwake.channel.invokeMethod<void>('set', on);
    } on MissingPluginException {
      // Kanalı olmayan ortam (test, masaüstü): ekran işletim sisteminin süresiyle kararır.
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint('[keep-awake] $e');
    }
  }
}
