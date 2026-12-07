import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/storage/cache_store.dart';
import '../widgets/task_dates.dart';

/// BU'AN "uygulamaya giriş" görevi: oturum açıkken uygulama açılınca ya da öne gelince günde bir
/// `POST buan/uygulama-girisi`. Sessizdir; puan Bursa Hesabı cüzdanına sunucuda yazılır. Mobil BU'AN kapalıysa
/// (503) ya da oturum mobil girişten değilse (403 `buan.mobil_kanal_gerekli`) o gün yeniden denenmez.
class BuanAppLoginReporter {
  BuanAppLoginReporter({
    required SessionController session,
    required CacheStore cache,
    required Future<ApiResult<int>> Function() send,
    DateTime Function()? clock,
  }) : _session = session,
       _cache = cache,
       _send = send,
       _clock = clock ?? DateTime.now;

  final SessionController _session;
  final CacheStore _cache;
  final Future<ApiResult<int>> Function() _send;
  final DateTime Function() _clock;
  static const _key = 'buan.app_login.day';

  AppLifecycleListener? _lifecycle;
  bool _busy = false;

  void start() {
    _session.addListener(_check);
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  void dispose() {
    _session.removeListener(_check);
    _lifecycle?.dispose();
  }

  void _check() => unawaited(report());

  /// Bugün gönderilmediyse ve oturum açıksa bir kez gönderir.
  Future<void> report() async {
    final today = isoDay(_clock());
    if (_busy || _session.isGuest || _cache.readString(_key) == today) return;
    _busy = true;
    try {
      final r = await _send();
      // Ağ hatasında (ya da 5xx dışı geçici durumda) bir sonraki açılışta yeniden denenir.
      final settled = switch (r) {
        Success() => true,
        Failure(:final error) => error.code == 'buan.mobil_kanal_gerekli' || error.code == 'buan.mobil_kapali' || error.code == 'rate_limit.asildi',
      };
      if (settled) await _cache.writeString(_key, today);
    } finally {
      _busy = false;
    }
  }
}
