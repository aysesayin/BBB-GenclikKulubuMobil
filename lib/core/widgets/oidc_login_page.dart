import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../l10n/l10n.dart';
import '../network/app_exception.dart';
import '../services/oidc_browser_flow.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'app_icons.dart';
import 'state_views.dart';

/// Bursa Hesabı giriş / kayıt penceresi (bkz. [WebViewOidcBrowserFlow]). Merkezin sayfaları burada açılır; dönüş
/// adresine ([matcher]) gidiş sayfa yüklenmeden durdurulur ve pencere o adresle kapanır (kişi kapatırsa `null`).
/// Üst çubuk açık sayfanın alanını gösterir (hesap.bursa.bel.tr; e-Devlet'te turkiye.gov.tr): kişi şifresini
/// nereye yazdığını görür.
class OidcLoginPage extends StatefulWidget {
  const OidcLoginPage({super.key, required this.authorizeUrl, required this.matcher});

  final Uri authorizeUrl;
  final OidcReturnMatcher matcher;

  @override
  State<OidcLoginPage> createState() => _OidcLoginPageState();
}

class _OidcLoginPageState extends State<OidcLoginPage> {
  late final WebViewController _controller;

  /// Ana çerçevenin son adresi (üst çubuktaki alan).
  late Uri _current = widget.authorizeUrl;
  int _progress = 0;

  /// En az bir sayfa yüklendi: yeniden denemede o sayfa tazelenir, yoksa tur baştan açılır.
  bool _loaded = false;
  bool _failed = false;
  bool _done = false;

  /// iOS: yönlendirmeyi kesince gelen "iptal" / "çerçeve yüklemesi kesildi" hataları gerçek hata değildir.
  static const _ignoredErrors = {-999, 102};

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigation,
          onPageStarted: _onUrl,
          onUrlChange: (c) => _onUrl(c.url),
          onPageFinished: (_) => _loaded = true,
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onWebResourceError: (e) {
            if (_done || e.isForMainFrame == false || _ignoredErrors.contains(e.errorCode)) return;
            if (mounted) setState(() => _failed = true);
          },
        ),
      );
    unawaited(_controller.loadRequest(widget.authorizeUrl));
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (widget.matcher.matches(uri)) {
      // Dönüş: sitenin sayfası hiç yüklenmez (kodu o harcamasın), pencere kapanır.
      _finish(uri);
      return NavigationDecision.prevent;
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      // tel:, mailto:, uygulama bağlantıları pencerede açılmaz; cihazdaki uygulamaya verilir. Cihazdaki dosyayı,
      // başka bir uygulamanın iç ekranını ya da betiği hedefleyen şemalar hiç açılmaz.
      if (request.isMainFrame && !_blockedSchemes.contains(uri.scheme.toLowerCase())) unawaited(_launchExternal(uri));
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  /// Giriş sayfalarından gelse de dışarı verilmeyen şemalar: `intent:` (Android'de herhangi bir uygulamanın dışa açık
  /// ekranını başlatabilir), cihazdaki dosya / içerik sağlayıcı, betik ve gömülü veri.
  static const _blockedSchemes = {'intent', 'android-app', 'file', 'content', 'javascript', 'data', 'blob', 'about'};

  /// Ana çerçevenin yeni adresi. Platform yönlendirmeyi [_onNavigation]'a bildirmediyse dönüş burada yakalanır;
  /// sitenin dönüş sayfası kodu ancak yüklenip çalışınca işlediğinden pencere hemen durdurulur.
  void _onUrl(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (_done || uri == null || !uri.hasScheme) return;
    if (widget.matcher.matches(uri)) {
      _finish(uri, stop: true);
      return;
    }
    if (uri.host.isEmpty) return;
    final changed = uri.host != _current.host || uri.scheme != _current.scheme;
    _current = uri;
    if (changed && mounted) setState(() {});
  }

  void _finish(Uri back, {bool stop = false}) {
    if (_done) return;
    _done = true;
    if (stop) unawaited(_controller.loadRequest(Uri.parse('about:blank')).catchError((Object _) {}));
    if (mounted) Navigator.of(context).pop(back);
  }

  /// Geri tuşu: pencerede önceki sayfa varsa ona, yoksa pencere kapanır (giriş iptal).
  Future<void> _back() async {
    if (!_failed && await _controller.canGoBack()) {
      await _controller.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _retry() async {
    setState(() {
      _failed = false;
      _progress = 0;
    });
    await (_loaded ? _controller.reload() : _controller.loadRequest(widget.authorizeUrl));
  }

  static Future<void> _launchExternal(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object catch (e) {
      debugPrint('[oidc] dış bağlantı açılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final secure = _current.scheme == 'https';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        backgroundColor: p.bg,
        appBar: AppBar(
          backgroundColor: p.bg,
          automaticallyImplyLeading: false,
          leading: AppIconButton(icon: AppIcons.close, semanticLabel: l.commonClose, onPressed: () => Navigator.of(context).pop()),
          titleSpacing: 0,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Bağlantı durumu yalnız ikon renginde değil: ekran okuyucuda adı var, güvensizse yazıyla da (WCAG 1.4.1).
              Icon(
                secure ? Icons.lock_rounded : Icons.lock_open_rounded,
                size: 16,
                color: secure ? p.mut : p.errorText,
                semanticLabel: secure ? l.a11ySecureConnection : l.a11yInsecureConnection,
              ),
              const SizedBox(width: 6),
              if (!secure) ...[
                ExcludeSemantics(
                  child: Text(l.a11yInsecureConnection, style: AppTypography.body(13, weight: FontWeight.w800, color: p.errorText)),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(_current.host, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(15, color: p.ink)),
              ),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: _progress < 100 && !_failed
                ? LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress / 100,
                    minHeight: 3,
                    color: p.teal,
                    backgroundColor: p.sf2,
                    semanticsLabel: l.a11yPageLoading,
                  )
                : const SizedBox(height: 3),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Stack(
            children: [
              Positioned.fill(child: WebViewWidget(controller: _controller)),
              if (_failed)
                Positioned.fill(
                  child: ColoredBox(color: p.bg, child: ErrorStateView(error: const NetworkException(), onRetry: _retry)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
