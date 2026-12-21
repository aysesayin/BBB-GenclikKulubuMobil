import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart' show Permission, PermissionCheckShortcuts;

import '../../../features/home/home_links.dart';
import '../../router/navigator_keys.dart';
import '../../session/session_controller.dart';
import 'push_banner.dart';
import 'push_payload.dart';

/// Push bildirimi. Sunucudaki bildirim merkezi (`bildirimlerim`) asıl kaynaktır; push yalnız haber verir.
///
/// - Token yalnız girişli kişi ve verilmiş izinle kaydedilir: açılışta, girişte ve FCM token'ı yenileyince.
/// - Çıkışta (token'lar silinmeden önce) sunucudaki kayıt silinir ve cihazın FCM token'ı geçersiz kılınır; sunucu
///   kaydı silinemese de önceki kişinin bildirimi bu cihaza düşmez.
/// - Öndeyken gelen bildirim üstte kısa şerit olarak gösterilir; dokunulan bildirim ilgili ekranı açar ve okundu olur.
abstract interface class PushService {
  /// Bu derlemede push kurulu mu (canlı mod + Firebase ayarı). Değilse izin kartı da gösterilmez.
  bool get available;

  Future<void> start();

  /// OS bildirim izni (iOS; Android 13+). Verildiyse token hemen kaydedilir.
  Future<bool> requestPermission();

  /// OS bildirim izninin şimdiki durumu (istem açmaz).
  Future<PushPermission> permission();

  /// Uygulama kapalıyken dokunulan bildirimin ekranı; açılış (splash) bittikten sonra bir kez alınır.
  Future<String?> takeLaunchRoute();

  /// Oturum girişsiz değişti (çocuk profili "Bu cihazı çocuğa ata": velinin oturumu sunucuda kapandı, push kaydı
  /// silindi): token yeni oturumla hemen yeniden kaydedilir. [refreshToken] yeni oturumun refresh token'ı
  /// (`X-Mevcut-Refresh-Token`). Hata fırlatmaz.
  Future<void> reRegister({String? refreshToken});
}

/// OS bildirim izni.
enum PushPermission {
  /// Verildi (iOS geçici izni dahil).
  granted,

  /// Verilmedi, istem açılabilir görünüyor: iOS'ta hiç sorulmadı; Android'de kapalı ve kalıcı ret bilinmiyor. Android
  /// 12 ve öncesinde (çalışma anı izni yok) ya da izlenmemiş kalıcı retten sonra istem yine açılmayabilir: soran taraf
  /// istem görünmezse Ayarlar'a geçer (bkz. `PushReprompt`).
  askable,

  /// Reddedildi, istem bir daha açılmaz (iOS'ta ret; Android 13+ iki ret): yalnız Ayarlar'dan açılır.
  blocked,

  /// Push bu derlemede kurulu değil ya da Firebase başlamadı.
  unavailable,
}

class DisabledPushService implements PushService {
  const DisabledPushService();

  @override
  bool get available => false;

  @override
  Future<void> start() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<PushPermission> permission() async => PushPermission.unavailable;

  @override
  Future<String?> takeLaunchRoute() async => null;

  @override
  Future<void> reRegister({String? refreshToken}) async {}
}

/// Sunucu kayıt uçları (`POST/DELETE cihazlar/token`); hata fırlatmaz (uç yayında değilse 404 yok sayılır).
/// [currentRefreshToken]: `X-Mevcut-Refresh-Token` değeri; verilmezse gönderim anındaki saklı jeton.
typedef RegisterDeviceToken =
    Future<void> Function({required String platform, required String token, required String appVersion, String? currentRefreshToken});
typedef UnregisterDeviceToken = Future<void> Function(String token);

class FirebasePushService implements PushService {
  FirebasePushService({
    required FirebaseOptions options,
    required SessionController session,
    required RegisterDeviceToken register,
    required UnregisterDeviceToken unregister,
    required Future<void> Function(String notificationId) markRead,
    VoidCallback? onReceived,
    Future<String> Function()? appVersion,
  })  : _options = options,
        _session = session,
        _register = register,
        _unregister = unregister,
        _markRead = markRead,
        _onReceived = onReceived,
        _appVersion = appVersion ?? _platformVersion;

  final FirebaseOptions _options;
  final SessionController _session;
  final RegisterDeviceToken _register;
  final UnregisterDeviceToken _unregister;
  final Future<void> Function(String) _markRead;

  /// Uygulama öndeyken bildirim geldi (zil rozetindeki okunmamış sayısı hemen yenilensin).
  final VoidCallback? _onReceived;
  final Future<String> Function() _appVersion;

  FirebaseMessaging? _fcm;
  bool _wasAuthenticated = false;

  /// Bu kurulumda sunucuya kaydedilen son token (çıkışta silinecek olan).
  String? _registered;
  PushPayload? _launch;
  final _started = Completer<void>();

  static Future<String> _platformVersion() async {
    final i = await PackageInfo.fromPlatform();
    return '${i.version}+${i.buildNumber}';
  }

  @override
  bool get available => true;

  @override
  Future<void> start() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
      final fcm = _fcm = FirebaseMessaging.instance;
      // iOS öndeyken sistem bildirimi gösterilmez; şerit uygulamanın içinde çizilir (Android'de zaten gösterilmez).
      await fcm.setForegroundNotificationPresentationOptions();
      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(PushPayload.fromData(m.data)));
      // ignore: deprecated_member_use, klasik FCM token'ı (bkz. _syncToken)
      fcm.onTokenRefresh.listen((t) => unawaited(_syncToken(token: t)));
      final initial = await fcm.getInitialMessage();
      if (initial != null) _launch = PushPayload.fromData(initial.data);

      _wasAuthenticated = _session.isAuthenticated;
      _session
        ..addListener(_onSession)
        ..addBeforeSignOut(_onSignOut);
      unawaited(_syncToken());
    } on Object catch (e) {
      // Firebase kurulamazsa uygulama push'suz çalışır.
      debugPrint('[push] start: $e');
      _fcm = null;
    } finally {
      if (!_started.isCompleted) _started.complete();
    }
  }

  @override
  Future<bool> requestPermission() async {
    final fcm = _fcm;
    if (fcm == null) return false;
    try {
      final s = await fcm.requestPermission();
      final ok = _granted(s.authorizationStatus);
      if (ok) unawaited(_syncToken());
      return ok;
    } on Object catch (e) {
      debugPrint('[push] permission: $e');
      return false;
    }
  }

  @override
  Future<PushPermission> permission() async {
    final fcm = _fcm;
    if (fcm == null) return PushPermission.unavailable;
    try {
      final s = (await fcm.getNotificationSettings()).authorizationStatus;
      if (_granted(s)) return PushPermission.granted;
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        return s == AuthorizationStatus.denied ? PushPermission.blocked : PushPermission.askable;
      }
      // Android 13+: iki retten sonra sistem istemi açmaz (permission_handler bunu izler).
      return await _androidPermanentlyDenied() ? PushPermission.blocked : PushPermission.askable;
    } on Object catch (e) {
      debugPrint('[push] settings: $e');
      return PushPermission.unavailable;
    }
  }

  @override
  Future<String?> takeLaunchRoute() async {
    await _started.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    final p = _launch;
    _launch = null;
    if (p == null) return null;
    _markOpened(p);
    return p.route;
  }

  static bool _granted(AuthorizationStatus s) => s == AuthorizationStatus.authorized || s == AuthorizationStatus.provisional;

  static Future<bool> _androidPermanentlyDenied() async {
    try {
      return await Permission.notification.isPermanentlyDenied;
    } on Object {
      return false; // bilinemedi: istem denenir, açılmazsa soran taraf Ayarlar'a geçer
    }
  }

  void _onSession() {
    final now = _session.isAuthenticated;
    if (now && !_wasAuthenticated) unawaited(_syncToken());
    _wasAuthenticated = now;
  }

  /// Girişli ve izin verilmişse token'ı sunucuya kaydeder (sunucu aynı token'ı günceller; her açılışta tekrar
  /// gönderilmesi "son görülme"yi tazeler ve kişiye bağlar).
  @override
  Future<void> reRegister({String? refreshToken}) async {
    await _started.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    await _syncToken(currentRefreshToken: refreshToken);
  }

  Future<void> _syncToken({String? token, String? currentRefreshToken}) async {
    final fcm = _fcm;
    if (fcm == null || !_session.isAuthenticated) return;
    try {
      if (!_granted((await fcm.getNotificationSettings()).authorizationStatus)) return;
      // FCM 17'nin FID ile kayıt (register / onRegistered) yolu yerine klasik token: sunucu HTTP v1 `message.token`
      // ile gönderir; FID hedefini sunucu kütüphanesi destekleyince geçilebilir.
      // ignore: deprecated_member_use
      final t = token ?? await fcm.getToken();
      if (t == null || t.isEmpty) return;
      await _register(platform: _platform, token: t, appVersion: await _appVersion(), currentRefreshToken: currentRefreshToken);
      _registered = t;
    } on Object catch (e) {
      // iOS'ta APNs token'ı henüz gelmemiş olabilir; onTokenRefresh ile tekrar denenir.
      debugPrint('[push] token: $e');
    }
  }

  Future<void> _onSignOut() async {
    final fcm = _fcm;
    if (fcm == null) return;
    final t = _registered;
    _registered = null;
    if (t != null) {
      try {
        await _unregister(t);
      } on Object catch (e) {
        debugPrint('[push] unregister: $e');
      }
    }
    try {
      // Sunucu kaydı silinemese de eski token geçersizleşir (sunucu ilk gönderimde UNREGISTERED alıp temizler).
      // ignore: deprecated_member_use
      await fcm.deleteToken();
    } on Object catch (e) {
      debugPrint('[push] deleteToken: $e');
    }
  }

  static String get _platform => defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID';

  void _onForeground(RemoteMessage m) {
    // Her push sunucuda yeni bir bildirim demek (yalnız veri taşıyan da): rozet 60 sn'lik sırayı beklemesin.
    _onReceived?.call();
    final n = m.notification;
    final title = n?.title?.trim() ?? '';
    if (title.isEmpty) return; // yalnız veri taşıyan mesaj: gösterilecek bir şey yok
    final overlay = rootNavigatorKey.currentState?.overlay;
    if (overlay == null) return;
    final payload = PushPayload.fromData(m.data);
    PushBanner.show(overlay, title: title, body: n?.body?.trim() ?? '', onTap: () => _open(payload));
  }

  void _open(PushPayload p) {
    _markOpened(p);
    final route = p.route;
    final context = rootNavigatorKey.currentContext;
    if (route == null || context == null) return;
    openRoute(context, route);
  }

  void _markOpened(PushPayload p) {
    final id = p.notificationId;
    if (id != null) unawaited(_markRead(id).catchError((Object e) => debugPrint('[push] read: $e')));
  }
}
