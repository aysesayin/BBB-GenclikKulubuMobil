import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

/// Veli onayı beklenirken durum yoklaması: [every]'de bir [onTick]. Uygulama arka plandayken (veli onayı için başka
/// uygulamaya geçilmiş olabilir) sayaç durur, boşuna istek gitmez; öne gelince hemen bir kez sorulur ve sayaç yeniden
/// kurulur. `inactive` geçicidir (bildirim çekmecesi, uygulama değiştirici): yoklama sürer.
class ChildApprovalPoller with WidgetsBindingObserver {
  ChildApprovalPoller({required this.every, required this.onTick});

  final Duration every;
  final void Function() onTick;

  Timer? _timer;
  bool _wanted = false;
  bool _background = false;
  bool _observing = false;

  /// Sayaç çalışıyor (yoklama istendi ve uygulama ön planda).
  bool get running => _timer != null;

  /// Yoklamayı başlatır (zaten çalışıyorsa sayaç olduğu gibi kalır).
  void start() {
    _wanted = true;
    if (!_observing) {
      _observing = true;
      final binding = WidgetsBinding.instance..addObserver(this);
      _background = _isBackground(binding.lifecycleState);
    }
    _sync();
  }

  void stop() {
    _wanted = false;
    _sync();
  }

  void dispose() {
    stop();
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _observing = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    final background = _isBackground(state);
    if (background == _background) return;
    _background = background;
    _sync();
    if (!background && _wanted) onTick();
  }

  void _sync() {
    if (_wanted && !_background) {
      _timer ??= Timer.periodic(every, (_) => onTick());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  static bool _isBackground(AppLifecycleState? s) =>
      s == AppLifecycleState.paused || s == AppLifecycleState.hidden || s == AppLifecycleState.detached;
}
