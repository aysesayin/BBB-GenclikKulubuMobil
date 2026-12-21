import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../widgets/oidc_login_page.dart';

/// Bursa Hesabı (OIDC) turu: yetkilendirme adresi uygulamanın içindeki pencerede ([OidcLoginPage]) açılır. Merkez
/// işi bitince dönüş adresine (`…/uygulama/giris-donus?code&state`, mobil kanal kapalıysa sitenin `…/giris/donus`'ü)
/// yönlendirir; pencere bu gidişi sayfa yüklenmeden yakalar ve kapanır. Kişi siteye düşmez, kod sitede harcanmaz;
/// App Link / Universal Link (assetlinks.json, apple-app-site-association) gerekmez.
///
/// Testlerde sahte uygulama ile değiştirilir.
abstract interface class OidcBrowserFlow {
  /// [authorizeUrl]'i pencerede açar, dönüşü bekler, `code` ve `state`'i döner. Kişi pencereyi kapatırsa, merkez hata
  /// dönerse ya da dönüş bu tura ait değilse [OidcCancelled] fırlatır.
  Future<OidcReturn> authorize(Uri authorizeUrl);

  /// Merkezin bu cihazdaki oturumunu kapatır (pencerenin çerezleri, yerel deposu ve önbelleği silinir): sonraki giriş
  /// şifre sorar, önceki kişinin sayfa verisi cihazda kalmaz.
  Future<void> signOut();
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

/// Pencerede yakalanacak dönüş adresleri: yalnız `https`, alan ve yol eşleşir (sondaki `/` ve sorgu önemsiz). Şifresiz
/// (`http`) adrese giden kod ve `state` yolda okunabilirdi; öyle bir dönüş yakalanmaz.
class OidcReturnMatcher {
  const OidcReturnMatcher(this.returnUrls);
  final List<Uri> returnUrls;

  bool matches(Uri uri) =>
      uri.scheme == 'https' &&
      returnUrls.any((r) => uri.host == r.host && _trimSlash(uri.path) == _trimSlash(r.path));

  static String _trimSlash(String path) => path.endsWith('/') ? path.substring(0, path.length - 1) : path;
}

/// Yakalanan dönüş adresinden turun sonucu. [expectedState] yetkilendirme adresindeki `state`'tir: başka `state`
/// taşıyan dönüş bu tura ait değildir; beklenen `state` boşsa hiçbir dönüş kabul edilmez (CSRF koruması olmadan tur
/// tamamlanmaz). Merkezin hatası (`error`, ör. `access_denied`) ve eksik dönüş [OidcCancelled].
OidcReturn readOidcReturn(Uri back, {required String? expectedState}) {
  if (expectedState == null || expectedState.isEmpty) throw const OidcCancelled(missingStateReason);
  final q = back.queryParameters;
  final error = q['error'];
  if (error != null) throw OidcCancelled(error);
  final code = q['code'], state = q['state'];
  if (code == null || code.isEmpty || state == null || state.isEmpty) throw const OidcCancelled('eksik dönüş');
  if (state != expectedState) throw const OidcCancelled('state');
  return OidcReturn(code: code, state: state);
}

/// Yetkilendirme adresinde `state` yok: tur açılmaz (sunucu her adrese rastgele `state` koyar, bkz.
/// `MerkeziGirisBaslatHandler.Yonlendir`; olmaması adresin sunucudan gelmediğini gösterir).
const missingStateReason = 'state yok';

/// Sunucunun verdiği yetkilendirme adresi `https` değil ya da Bursa Hesabı alanında değil (`AppException.code`): pencere
/// açılmaz. Giriş paneli bunu ayrı mesajla gösterir.
const oidcUnsafeRedirectCode = 'merkezi_kimlik.adres_guvensiz';

/// Pencereyi kuran işlev; testte sahte sayfa verilir. Sayfa yakalanan dönüş adresiyle kapanır, kişi kapatırsa `null`.
typedef OidcPageBuilder = Widget Function(Uri authorizeUrl, OidcReturnMatcher matcher);

class WebViewOidcBrowserFlow implements OidcBrowserFlow {
  /// [navigatorKey]: pencerenin açılacağı kök gezgin. [returnUrls]: mobil kanal + sitenin dönüşü.
  WebViewOidcBrowserFlow({
    required GlobalKey<NavigatorState> navigatorKey,
    required List<Uri> returnUrls,
    OidcPageBuilder? page,
    Future<void> Function()? clearCookies,
    Future<void> Function()? clearStorage,
  }) : _navigatorKey = navigatorKey,
       _matcher = OidcReturnMatcher(returnUrls),
       _page = page ?? ((url, matcher) => OidcLoginPage(authorizeUrl: url, matcher: matcher)),
       _clearCookies = clearCookies ?? _clearWebViewCookies,
       _clearStorage = clearStorage ?? _clearWebViewStorage;

  final GlobalKey<NavigatorState> _navigatorKey;
  final OidcReturnMatcher _matcher;
  final OidcPageBuilder _page;
  final Future<void> Function() _clearCookies;

  /// Pencerenin yerel deposu (localStorage) ve önbelleği.
  final Future<void> Function() _clearStorage;

  /// Aynı anda tek pencere: açıkken gelen ikinci tur reddedilir (çift dokunuş vb.).
  bool _open = false;

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl) async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) throw const OidcCancelled('navigator');
    if (_open) throw const OidcCancelled('busy');
    final expectedState = authorizeUrl.queryParameters['state'];
    if (expectedState == null || expectedState.isEmpty) throw const OidcCancelled(missingStateReason);
    _open = true;
    try {
      final back = await navigator.push<Uri>(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => _page(authorizeUrl, _matcher)),
      );
      if (back == null) throw const OidcCancelled('closed');
      return readOidcReturn(back, expectedState: expectedState);
    } finally {
      _open = false;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _clearCookies();
    } on Object catch (e) {
      // Çerezler silinemezse çıkış yine tamamlanır; sonraki giriş merkezde açık oturumla şifresiz geçebilir.
      debugPrint('[oidc] pencere çerezleri silinemedi: $e');
    }
    try {
      await _clearStorage();
    } on Object catch (e) {
      debugPrint('[oidc] pencere deposu / önbelleği silinemedi: $e');
    }
  }

  static Future<void> _clearWebViewCookies() async {
    await WebViewCookieManager().clearCookies();
  }

  /// Giriş penceresi varsayılan veri deposunu kullanır (Android'de uygulamanın WebView'i, iOS'ta varsayılan
  /// `WKWebsiteDataStore`): yeni bir denetleyiciyle silmek aynı depoyu siler. Önbellek de silinir (merkezin sayfaları
  /// ve kişiye özel yanıtları cihazda kalmasın).
  static Future<void> _clearWebViewStorage() async {
    final controller = WebViewController();
    try {
      await controller.clearLocalStorage();
    } finally {
      await controller.clearCache();
    }
  }
}
