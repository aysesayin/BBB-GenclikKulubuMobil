import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/storage/cache_store.dart';
import '../buan_task_events.dart';
import '../widgets/task_dates.dart';

/// BU'AN "uygulamaya giriş" görevi: oturum açıkken uygulama açılınca ya da öne gelince günde bir
/// `POST buan/uygulama-girisi`. Sessizdir; puan Bursa Hesabı cüzdanına sunucuda yazılır. Mobil BU'AN kapalıysa
/// (503) o gün yeniden denenmez. Oturum mobil girişten değilse (403 `buan.mobil_kanal_gerekli`) gün kapanmaz:
/// aynı gün mobil girişle yeniden oturum açılınca denenir. Kayıt hesaba bağlıdır ve çıkışta silinir. Başarıda
/// [BuanTaskEvents.changed] (görev listesi ve bakiye yenilenir).
class BuanAppLoginReporter {
  BuanAppLoginReporter({
    required SessionController session,
    required CacheStore cache,
    required Future<ApiResult<int>> Function() send,
    DateTime Function()? clock,
    bool Function()? allowed,
    this.allowedChanges,
  }) : _session = session,
       _allowed = allowed,
       _cache = cache,
       _send = send,
       _clock = clock ?? DateTime.now;

  final SessionController _session;
  final CacheStore _cache;
  final Future<ApiResult<int>> Function() _send;
  final DateTime Function() _clock;

  /// [allowed]: false iken (çocuk oturumunda BUAN izni kapalı) istek gitmez; [allowedChanges] değişince yeniden
  /// denenir (izin açılınca).
  final bool Function()? _allowed;
  final Listenable? allowedChanges;
  // `user.` öneki: çıkışta (clearApiCache) silinir; değerde hesap kimliği de tutulur.
  static const _key = 'user.buan.app_login.day';

  AppLifecycleListener? _lifecycle;
  bool _busy = false;

  void start() {
    _session.addListener(_check);
    allowedChanges?.addListener(_check);
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  void dispose() {
    _session.removeListener(_check);
    allowedChanges?.removeListener(_check);
    _lifecycle?.dispose();
  }

  void _check() => unawaited(report());

  /// Bugün gönderilmediyse ve oturum açıksa bir kez gönderir.
  Future<void> report() async {
    final today = '${isoDay(_clock())}|${_session.user?.id ?? ''}'; // gün + hesap
    if (_busy || _session.isGuest || !(_allowed?.call() ?? true) || _cache.readString(_key) == today) return;
    _busy = true;
    try {
      final r = await _send();
      // Ağ hatasında, 5xx'te ve 429'da (`rate_limit.asildi`: istek işlenmedi, günün puanı yanmasın) bir sonraki
      // açılışta yeniden denenir.
      final settled = switch (r) {
        Success() => true,
        Failure(:final error) => error.code == 'buan.mobil_kapali',
      };
      if (settled) await _cache.writeString(_key, today);
      if (r is Success) BuanTaskEvents.changed();
    } finally {
      _busy = false;
    }
  }
}
