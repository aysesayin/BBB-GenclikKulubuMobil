import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/storage/cache_store.dart';
import '../buan_task_events.dart';
import '../widgets/task_dates.dart';
import 'view_model/step_source.dart' show maxDailySteps;

/// BU'AN adım görevi: adım ekranı açılmasa da uygulama açılınca ve öne gelince günün toplamı (Apple Sağlık / Health
/// Connect) `POST buan/adim` ile bildirilir; eşiği geçen ADIM görevi sunucuda kendiliğinden tamamlanır (onaysız
/// görevde puan hemen yazılır). İzin istemez: izin adım ekranında verilir, verilmediyse okuma boş döner ve bir şey
/// gönderilmez. Toplam son gönderilenden büyük değilse gönderilmez; gece yarısından sonra dünün son toplamı bir kez.
/// Mobil BU'AN kapalıysa (503 `buan.mobil_kapali`) o gün yeniden denenmez; oturum mobil girişten değilse (403
/// `buan.mobil_kanal_gerekli`) gün kapanmaz, aynı gün mobil girişle yeniden denenir.
class BuanStepsReporter {
  BuanStepsReporter({
    required SessionController session,
    required CacheStore cache,
    required Future<int?> Function() today,
    required Future<int?> Function() yesterday,
    required Future<ApiResult<Object?>> Function({required String date, required int steps}) send,
    DateTime Function()? clock,
    this.minInterval = const Duration(minutes: 15),
    bool Function()? allowed,
    this.allowedChanges,
  }) : _session = session,
       _allowed = allowed,
       _cache = cache,
       _today = today,
       _yesterday = yesterday,
       _send = send,
       _clock = clock ?? DateTime.now;

  final SessionController _session;
  final CacheStore _cache;
  final Future<int?> Function() _today;
  final Future<int?> Function() _yesterday;
  final Future<ApiResult<Object?>> Function({required String date, required int steps}) _send;
  final DateTime Function() _clock;

  /// [allowed]: false iken (çocuk oturumunda BUAN izni kapalı) istek gitmez; [allowedChanges] değişince yeniden
  /// denenir (izin açılınca).
  final bool Function()? _allowed;
  final Listenable? allowedChanges;

  /// Öne gelişler arasında en az bu kadar (sunucu dakikada 6 istek kabul eder; belge 15–30 dk önerir).
  final Duration minInterval;

  // `user.` öneki: çıkışta silinir. Değer `gün|hesap|toplam`.
  static const _sentKey = 'user.buan.steps.sent';
  static const _yesterdayKey = 'user.buan.steps.yesterday';
  static const _offKey = 'user.buan.steps.off';

  AppLifecycleListener? _lifecycle;
  bool _busy = false;
  DateTime? _lastRun;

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

  /// Oturum açıksa bugünün (ve gerekiyorsa dünün) toplamını bir kez bildirir.
  Future<void> report() async {
    final now = _clock();
    final user = _session.user?.id ?? '';
    if (_busy || _session.isGuest || !(_allowed?.call() ?? true)) return;
    if (_lastRun case final t? when now.difference(t) < minInterval) return;
    final day = '${isoDay(now)}|$user';
    if (_cache.readString(_offKey) == day) return;
    _busy = true;
    _lastRun = now;
    try {
      if (!await _sendYesterday(now, user)) return;
      final total = await _today();
      // Tavanı aşan toplam hatalı okumadır (kaynaklar zaten ayıklar): gönderilmez, sunucu da reddederdi.
      if (total == null || total <= 0 || total > maxDailySteps) return;
      final prev = _cache.readString(_sentKey)?.split('|');
      final sent = prev != null && prev.length == 3 && '${prev[0]}|${prev[1]}' == day ? int.tryParse(prev[2]) ?? 0 : 0;
      if (total <= sent) return;
      final r = await _send(date: isoDay(now), steps: total);
      if (await _settle(r, day)) {
        await _cache.writeString(_sentKey, '$day|$total');
        // Eşik görevi tamamlanmış ya da onaya düşmüş olabilir: görev listesi ve bakiye yenilensin.
        BuanTaskEvents.changed();
      }
    } finally {
      _busy = false;
    }
  }

  /// Dünün son toplamı (günde bir). false: mobil kanal kapalı, bugün başka deneme yok.
  Future<bool> _sendYesterday(DateTime now, String user) async {
    final mark = '${isoDay(now)}|$user';
    if (_cache.readString(_yesterdayKey) == mark) return true;
    final total = await _yesterday();
    if (total == null || total <= 0 || total > maxDailySteps) return true;
    final r = await _send(date: isoDay(now.subtract(const Duration(days: 1))), steps: total);
    final ok = await _settle(r, '${isoDay(now)}|$user');
    // Tarih geçersiz ya da tavan aşıldı (422) da kapanır: aynı değer her öne gelişte yeniden gönderilmez.
    if (ok || (r is Failure && const {'buan.adim_tarihi_gecersiz', 'buan.adim_tavan_asildi'}.contains(r.error.code))) {
      await _cache.writeString(_yesterdayKey, mark);
    }
    if (ok) BuanTaskEvents.changed();
    return _cache.readString(_offKey) != '${isoDay(now)}|$user';
  }

  /// Başarılıysa true. Mobil kanal kapalıysa o günü kapatır; diğer hatalar bir sonraki öne gelişte yeniden denenir.
  Future<bool> _settle(ApiResult<Object?> r, String day) async {
    if (r is Success) return true;
    final code = (r as Failure).error.code;
    if (code == 'buan.mobil_kapali') await _cache.writeString(_offKey, day);
    return false;
  }
}
