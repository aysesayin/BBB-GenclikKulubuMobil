import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

/// Canlı kontenjan yoklaması: [every]'de bir [onTick]. Uygulama ön planda (resumed) değilken ya da seans ekranının
/// üstünde başka bir ekran (başvuru, sepet) açıkken ağ yenilemesi boşuna pil ve veri harcar: sayaç durur; yeniden
/// başlarken süresi dolduysa hemen bir kez yenilenir ve sayaç yeniden kurulur.
class SessionPoller {
  SessionPoller({required this.every, required this.onTick, required DateTime Function() now}) : _now = now;

  final Duration every;
  final void Function() onTick;
  final DateTime Function() _now;

  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _foreground = true;
  bool _visible = true;
  bool _disposed = false;
  DateTime? _polledAt;

  /// Sayaç çalışıyor.
  bool get running => _timer != null;

  /// Veri (yeniden) yüklendi: süre baştan sayılır. İlk çağrıda uygulama yaşam döngüsü dinlenmeye başlar.
  void start() {
    _polledAt = _now();
    if (_lifecycle != null || _disposed) return;
    final s = WidgetsBinding.instance.lifecycleState;
    _foreground = s == null || s == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _sync();
  }

  /// Ekran en üstte mi (View `TickerMode` ile bildirir).
  set visible(bool value) {
    if (value == _visible) return;
    _visible = value;
    _sync();
  }

  void _onLifecycle(AppLifecycleState s) {
    final foreground = s == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    _sync();
  }

  void _sync() {
    if (_lifecycle == null || _disposed) return;
    if (!_foreground || !_visible) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    if (_polledAt case final t? when _now().difference(t) >= every) _tick();
    _timer = Timer.periodic(every, (_) => _tick());
  }

  void _tick() {
    _polledAt = _now();
    onTick();
  }

  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    _timer?.cancel();
    _timer = null;
  }
}
