import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/network/api_result.dart';
import '../../core/session/session_controller.dart';
import '../../data/repositories/notification_repository.dart';

/// Zil rozetinin okunmamış sayısı (`GET bildirimlerim/okunmamis-sayisi`). Yalnız biri dinlerken, oturum açıkken ve
/// uygulama ön plandayken [interval] aralıkla sorulur; arka plana geçince durur, öne gelince hemen yenilenir.
class UnreadNotifications extends ChangeNotifier with WidgetsBindingObserver {
  UnreadNotifications(
    this._repo, {
    required SessionController session,
    this.interval = const Duration(seconds: 60),
    bool observeLifecycle = true,
  }) : _session = session {
    _session.addListener(_onSession);
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
  }

  final NotificationRepository _repo;
  final SessionController _session;
  final Duration interval;

  bool _observing = false;
  bool _foreground = true;
  bool _disposed = false;
  Timer? _timer;
  bool _inFlight = false;

  /// Son başarılı okuma. Zil yeniden bağlanınca (ana sayfada geri kaydırma, sayfa değişimi) sayı [interval]'dan
  /// tazeyse hemen yeniden sorulmaz; öne gelişte ve oturum değişince her zaman sorulur.
  DateTime? _readAt;

  int? _count;

  /// Sunucudan okunmuş son sayı; henüz okunmadıysa null (çağıran kendi değerini gösterir).
  int? get count => _count;

  bool get polling => _timer != null;

  Future<void> refresh() async {
    if (!_session.isAuthenticated || _inFlight || _disposed) return;
    _inFlight = true;
    final r = await _repo.unreadCount();
    _inFlight = false;
    if (_disposed || !_session.isAuthenticated) return;
    // Hata: son bilinen sayı kalır (rozet titremesin).
    if (r case Success(:final data)) {
      _readAt = DateTime.now();
      _set(data);
    }
  }

  /// Bildirim açıldı: sunucu yanıtını beklemeden bir eksilir.
  void decrement() {
    if (_count case final c? when c > 0) _set(c - 1);
  }

  /// Tümü okundu.
  void clear() => _set(0);

  void _set(int value) {
    if (_count == value) return;
    _count = value;
    notifyListeners();
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _sync(onlyIfStale: true);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!_disposed) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _foreground = true;
      case AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached:
        _foreground = false;
      case AppLifecycleState.inactive:
        return; // geçici (bildirim çekmecesi, uygulama değiştirici): sayaç sürer
    }
    _sync();
  }

  void _onSession() {
    if (!_session.isAuthenticated) {
      _readAt = null;
      _set(0);
    }
    _sync();
  }

  void _sync({bool onlyIfStale = false}) {
    final active = hasListeners && _foreground && _session.isAuthenticated;
    if (active && _timer == null) {
      _timer = Timer.periodic(interval, (_) => refresh());
      final read = _readAt;
      if (!onlyIfStale || read == null || DateTime.now().difference(read) >= interval) unawaited(refresh());
    } else if (!active) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _session.removeListener(_onSession);
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
