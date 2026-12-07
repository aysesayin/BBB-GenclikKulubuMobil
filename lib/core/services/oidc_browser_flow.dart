import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../storage/cache_store.dart';

/// Bursa Hesabı (OIDC) için tarayıcı turu: yetkilendirme adresi sistem tarayıcısında
/// açılır; merkez dönüş adresine (`…/uygulama/giris-donus?code&state`, mobil kanal kapalıysa sitenin
/// `…/giris/donus`'ü) döner ve bu adres App Link / Universal Link olarak uygulamaya gelir.
///
/// Dönüş, giriş ekranı beklerken gelmeyebilir: merkezdeki kayıt sihirbazı (kimlik, SMS kodu, e-posta ve şifre)
/// [authorize] beklemesinden uzun sürebilir ya da işletim sistemi arka plandaki uygulamayı kapatır ve dönüş
/// bağlantısı onu yeniden açar. Bu yüzden bağlantılar uygulama açılışından itibaren dinlenir ([start]); bu
/// cihazın başlattığı bir tura ait olup bekleyeni olmayan dönüşler [lateReturns]'e düşer.
///
/// Testlerde sahte uygulama ile değiştirilir.
abstract interface class OidcBrowserFlow {
  /// Dönüş bağlantılarını dinlemeye başlar (uygulama açılışında bir kez; tekrar çağrı etkisiz).
  void start();

  /// [authorizeUrl]'i açar, dönüşü bekler, `code` ve `state`'i döner. Kişi vazgeçerse, tarayıcı açılamazsa ya da
  /// [timeout] dolarsa [OidcCancelled] fırlatır; süre dolduktan sonra gelen dönüş [lateReturns]'e düşer.
  Future<OidcReturn> authorize(Uri authorizeUrl, {Duration timeout = const Duration(minutes: 5)});

  /// Bu cihazın başlattığı bir tura ait olup [authorize] artık beklemiyorken gelen dönüşler (tek dinleyici;
  /// dinleyici bağlanana kadar biriktirilir).
  Stream<OidcReturn> get lateReturns;

  /// Merkezin çıkış adresini (isteğe bağlı) tarayıcıda açar.
  Future<void> openLogout(Uri logoutUrl);
}

class OidcReturn {
  const OidcReturn({required this.code, required this.state});
  final String code, state;
}

final class OidcCancelled implements Exception {
  const OidcCancelled([this.reason]);
  final String? reason;

  @override
  String toString() => 'OidcCancelled($reason)';
}

class AppLinksOidcBrowserFlow implements OidcBrowserFlow {
  /// [returnUrls]: kabul edilen dönüş adresleri (mobil kanal + sitenin dönüşü). [links] ve [launch] testte verilir;
  /// varsayılanlar app_links akışı ve dış tarayıcı.
  AppLinksOidcBrowserFlow({
    required CacheStore cache,
    required List<Uri> returnUrls,
    Stream<Uri>? links,
    Future<bool> Function(Uri url)? launch,
    DateTime Function()? clock,
  }) : _cache = cache,
       _returnUrls = returnUrls,
       _links = links,
       _launch = launch ?? _launchExternal,
       _clock = clock ?? DateTime.now;

  final CacheStore _cache;
  final List<Uri> _returnUrls;
  final Stream<Uri>? _links;
  final Future<bool> Function(Uri url) _launch;
  final DateTime Function() _clock;

  /// Başlatılan turların `state` → başlangıç anı (uygulama kapanıp açılsa da kalır). Yalnız buradaki `state` ile
  /// gelen dönüş kabul edilir: başkasının ürettiği ya da eski bir bağlantı oturum açtıramaz.
  static const _kPending = 'oidc.pending';

  /// Sunucu `state`'i 10 dk saklar; daha eski dönüşü reddeder (`giris.durum_gecersiz`) ama dönüşün bu cihazdan
  /// başlatıldığı bir süre daha tanınır ki uygulama kişiyi yeni bir turla içeri alabilsin.
  static const pendingLifetime = Duration(hours: 1);

  StreamSubscription<Uri>? _sub;
  Completer<OidcReturn>? _waiter;
  final _late = StreamController<OidcReturn>();

  @override
  Stream<OidcReturn> get lateReturns => _late.stream;

  @override
  void start() {
    // app_links, dinleyici yokken gelen ilk bağlantıyı saklar ve ilk dinleyiciye verir: uygulamayı dönüş
    // bağlantısı açtıysa (soğuk açılış) o dönüş de buraya düşer.
    _sub ??= (_links ?? AppLinks().uriLinkStream).listen(_onLink, onError: (Object e) => debugPrint('[oidc] bağlantı: $e'));
  }

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl, {Duration timeout = const Duration(minutes: 5)}) async {
    start();
    final state = authorizeUrl.queryParameters['state'];
    if (state != null && state.isNotEmpty) await _remember(state);
    // Önceki bekleme hâlâ açıksa yenisi devralır (aynı anda tek tarayıcı turu beklenir).
    final previous = _waiter;
    if (previous != null && !previous.isCompleted) previous.completeError(const OidcCancelled('superseded'));
    final waiter = _waiter = Completer<OidcReturn>();
    try {
      final opened = await _launch(authorizeUrl).catchError((Object _) => false);
      if (!opened) throw const OidcCancelled('launch');
      return await waiter.future.timeout(timeout, onTimeout: () => throw const OidcCancelled('timeout'));
    } finally {
      if (identical(_waiter, waiter)) _waiter = null;
    }
  }

  @override
  Future<void> openLogout(Uri logoutUrl) => _launch(logoutUrl);

  void _onLink(Uri uri) {
    if (!_isReturn(uri)) return;
    final q = uri.queryParameters;
    final code = q['code'], state = q['state'], error = q['error'];
    // Tanınan `state` tek kullanımlıktır: aynı bağlantı ikinci kez gelirse (yeniden teslim) yok sayılır.
    final known = state != null && _take(state);
    // Açık bekleme varsa dönüş ona; yoksa (süre doldu, uygulama yeniden açıldı) geç dönüşlere.
    final waiter = switch (_waiter) {
      final w? when !w.isCompleted => w,
      _ => null,
    };

    if (error != null || code == null || state == null) {
      // Merkezde vazgeçildi ya da eksik dönüş: yalnız bekleyen tur sonlanır (ona ait değilse yok sayılır).
      if (waiter != null && (state == null || known)) {
        waiter.completeError(OidcCancelled(error ?? q['error_description'] ?? 'eksik dönüş'));
      }
      return;
    }
    if (!known) {
      debugPrint('[oidc] tanınmayan ya da kullanılmış dönüş yok sayıldı');
      return;
    }
    final ret = OidcReturn(code: code, state: state);
    if (waiter != null) {
      waiter.complete(ret);
    } else {
      _late.add(ret);
    }
  }

  Map<String, DateTime> _pending() {
    final raw = _cache.readJson(_kPending) ?? const <String, dynamic>{};
    final now = _clock();
    final pending = <String, DateTime>{};
    for (final e in raw.entries) {
      final at = DateTime.tryParse('${e.value}');
      if (at != null && now.difference(at) < pendingLifetime) pending[e.key] = at;
    }
    return pending;
  }

  Future<void> _remember(String state) => _save(_pending()..[state] = _clock());

  /// [state] bu cihazın başlattığı, ömrü dolmamış bir tura aitse kaydı siler ve true döner.
  bool _take(String state) {
    final pending = _pending();
    if (pending.remove(state) == null) return false;
    unawaited(_save(pending));
    return true;
  }

  Future<void> _save(Map<String, DateTime> pending) => pending.isEmpty
      ? _cache.remove(_kPending)
      : _cache.writeJson(_kPending, {for (final e in pending.entries) e.key: e.value.toIso8601String()});

  bool _isReturn(Uri uri) => _returnUrls.any((r) => uri.host == r.host && _trimSlash(uri.path) == _trimSlash(r.path));

  static String _trimSlash(String path) => path.replaceAll(RegExp(r'/$'), '');

  static Future<bool> _launchExternal(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);
}
