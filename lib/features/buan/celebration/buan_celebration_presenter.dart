import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_result.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../data/models/buan/buan_celebration.dart';
import 'buan_celebration_card.dart';

/// Kazanım kutlaması (`buan/kutlamalar`, web ile ortak "görüldü" damgası). Uygulama açılınca, öne gelince,
/// `uygulama-girisi` / `adim` yanıtından sonra ve görev ekranından çıkınca sorulur; öğe varsa konfetili kart açılır,
/// kart kapanınca yanıttaki `sonAn` ile `goruldu` çağrılır. Ödeme ve giriş akışında (açılış ekranı dahil) gösterilmez;
/// orada gelen tetik bekler, o akıştan çıkılınca sorulur.
class BuanCelebrationPresenter {
  BuanCelebrationPresenter({
    required SessionController session,
    required Future<ApiResult<BuanCelebration>> Function() fetch,
    required Future<ApiResult<void>> Function(String at) markSeen,
    required BuildContext? Function() context,
    required String Function() location,
    DateTime Function()? clock,
    bool Function()? allowed,
    this.allowedChanges,
  }) : _session = session,
       _allowed = allowed,
       _fetch = fetch,
       _markSeen = markSeen,
       _context = context,
       _location = location,
       _clock = clock ?? DateTime.now;

  final SessionController _session;
  final Future<ApiResult<BuanCelebration>> Function() _fetch;
  final Future<ApiResult<void>> Function(String at) _markSeen;
  final BuildContext? Function() _context;
  final String Function() _location;
  final DateTime Function() _clock;

  /// [allowed]: false iken (çocuk oturumunda BUAN izni kapalı) istek gitmez; [allowedChanges] değişince yeniden
  /// denenir (izin açılınca).
  final bool Function()? _allowed;
  final Listenable? allowedChanges;

  /// Sunucu sınırı izleme uçlarıyla ortak (dakikada 20): ardışık sorgular arasında en az bu kadar.
  static const minGap = Duration(seconds: 20);

  /// Bu yollarda kart açılmaz (ödeme, giriş, açılış akışı); gelen tetik bekler, bu yollardan çıkılınca sorulur.
  static const _quietPrefixes = [
    Routes.payment,
    Routes.purchase,
    Routes.login,
    Routes.register,
    Routes.splash,
    Routes.appearance,
    Routes.onboarding,
    Routes.welcome,
    Routes.permissions,
    Routes.prePermission,
  ];

  AppLifecycleListener? _lifecycle;
  bool _busy = false, _showing = false;
  DateTime? _last;
  String? _lastPath;

  /// Sessiz yolda gelen tetik (ör. açılıştaki soru açılış ekranındayken): sessiz olmayan yola geçilince sorulur.
  bool _deferred = false;

  void start() {
    _session.addListener(_onSession);
    allowedChanges?.addListener(_onSession);
    _lifecycle = AppLifecycleListener(onResume: check);
    check();
  }

  void dispose() {
    _session.removeListener(_onSession);
    allowedChanges?.removeListener(_onSession);
    _lifecycle?.dispose();
  }

  void _onSession() => check();

  /// Yol değişince: görev ekranından (`/buan/...`) çıkıldıysa ya da sessiz yolda bekleyen tetik varken sessiz olmayan
  /// yola geçildiyse sorulur. [path] ekrandaki (en üstteki, `push` ile açılan dahil) sayfanın yoludur.
  void onRoute(String path) {
    final prev = _lastPath;
    _lastPath = path;
    final leftTask = prev != null && prev != path && prev.startsWith('${Routes.buan}/') && !path.startsWith(prev);
    if (leftTask || (_deferred && !isQuiet(path))) check(force: true);
  }

  /// [force]: olay ucu yanıtı ya da görev ekranı kapanışı; yine de [minGap]'e uyar ama aradaki tetik kaybolmaz.
  void check({bool force = false}) => unawaited(_run(force: force));

  bool get _quiet => isQuiet(_location());

  /// Kart bu yolda açılmaz. Boş yol: yönlendirme henüz oturmadı (açılış ekranından önceki ilk kare).
  static bool isQuiet(String path) => path.isEmpty || _quietPrefixes.any(path.startsWith);

  Future<void> _run({bool force = false}) async {
    if (_busy || _showing || _session.isGuest || !(_allowed?.call() ?? true)) return;
    final now = _clock();
    if (_last case final last? when now.difference(last) < minGap) {
      if (force) Timer(minGap - now.difference(last), check);
      return;
    }
    if (_quiet) {
      _deferred = true; // sessiz yoldan çıkılınca sorulur (onRoute)
      return;
    }
    _busy = true;
    _deferred = false;
    _last = now;
    try {
      final r = await _fetch();
      final data = r.dataOrNull;
      if (data == null || data.isEmpty || _session.isGuest) return;
      if (_quiet) {
        // Yanıt beklenirken ödeme / giriş akışına geçildi: kart o akıştan çıkılınca açılır.
        _deferred = true;
        return;
      }
      final context = _context();
      if (context == null || !context.mounted) return;
      _showing = true;
      await BuanCelebrationCard.show(context, data);
      if (data.lastAt case final at?) await _markSeen(at);
    } finally {
      _busy = false;
      _showing = false;
    }
  }
}
