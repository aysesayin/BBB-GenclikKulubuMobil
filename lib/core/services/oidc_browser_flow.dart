import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

/// Bursa Hesabı (OIDC) için tarayıcı turu: yetkilendirme adresi sistem tarayıcısında
/// açılır; merkez `ApiConfig.oidcReturnUrl`'e (`…/giris/donus?code&state`) döner ve
/// bu adres App Link / Universal Link olarak uygulamaya gelir.
///
/// Testlerde sahte uygulama ile değiştirilir (`FakeOidcBrowserFlow`).
abstract interface class OidcBrowserFlow {
  /// [authorizeUrl]'i açar, [returnUrl] ile başlayan dönüşü bekler, `code` ve `state`'i döner.
  Future<OidcReturn> authorize(Uri authorizeUrl, {required Uri returnUrl, Duration timeout = const Duration(minutes: 5)});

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
}

class AppLinksOidcBrowserFlow implements OidcBrowserFlow {
  AppLinksOidcBrowserFlow([AppLinks? links]) : _links = links ?? AppLinks();

  final AppLinks _links;

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl, {required Uri returnUrl, Duration timeout = const Duration(minutes: 5)}) async {
    final completer = Completer<OidcReturn>();
    final sub = _links.uriLinkStream.listen((uri) {
      if (completer.isCompleted || !_isReturn(uri, returnUrl)) return;
      final code = uri.queryParameters['code'], state = uri.queryParameters['state'];
      final error = uri.queryParameters['error'];
      if (error != null || code == null || state == null) {
        completer.completeError(OidcCancelled(error ?? uri.queryParameters['error_description']));
      } else {
        completer.complete(OidcReturn(code: code, state: state));
      }
    });
    try {
      final opened = await launchUrl(authorizeUrl, mode: LaunchMode.externalApplication);
      if (!opened) throw const OidcCancelled('launch');
      return await completer.future.timeout(timeout, onTimeout: () => throw const OidcCancelled('timeout'));
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> openLogout(Uri logoutUrl) => launchUrl(logoutUrl, mode: LaunchMode.externalApplication);

  static bool _isReturn(Uri uri, Uri returnUrl) =>
      uri.host == returnUrl.host && uri.path.replaceAll(RegExp(r'/$'), '') == returnUrl.path.replaceAll(RegExp(r'/$'), '');
}
