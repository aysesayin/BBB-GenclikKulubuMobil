import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../view_model/payment_view_model.dart';

/// Bankanın 3D Secure adımı: sitenin ara sayfası (`/odeme/3d/{no}`, form POST) ya da bankanın adresi (GET). Banka
/// sitenin `/odeme/donus/{no}` rotasına döner; site sonucu API'ye iletip `/odeme?deneme=` adresine yönlendirince
/// görünüm kapanır ([onReturned]) ve sonuç durum yoklamasıyla alınır. Banka dönüş rotasına gelince [onReplied]
/// (tahsilat bu adımda yapılır). Sitenin ara sayfası açılamazsa ya da ana çerçeve yüklenemezse [onFailed].
class BankWebView extends StatefulWidget {
  const BankWebView({super.key, required this.page, required this.onReturned, required this.onFailed, required this.onReplied});

  final BankPage page;
  final VoidCallback onReturned, onFailed, onReplied;

  @override
  State<BankWebView> createState() => _BankWebViewState();
}

class _BankWebViewState extends State<BankWebView> {
  late final WebViewController _controller;
  bool _done = false;
  bool _replied = false;
  int _progress = 0;

  /// Ana çerçevenin son adresi: iOS HTTP hatasında istek gelmez (WKWebView), hata bu adrese aittir.
  Uri? _current;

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
          onPageStarted: _check,
          onUrlChange: (c) => _check(c.url),
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onHttpError: (e) {
            final uri = e.request?.uri ?? e.response?.uri ?? _current;
            if (uri != null && _isBankPage(uri) && (e.response?.statusCode ?? 0) >= 400) _fail();
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == false || _ignoredErrors.contains(e.errorCode)) return;
            _fail();
          },
        ),
      );
    final body = widget.page.body;
    _controller.loadRequest(
      widget.page.uri,
      method: body == null ? LoadRequestMethod.get : LoadRequestMethod.post,
      headers: body == null ? const {} : const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: body == null ? null : Uint8List.fromList(utf8.encode(Uri(queryParameters: body).query)),
    );
  }

  /// Sitenin kendi 3D ara sayfası (bankanın sayfaları değil).
  bool _isBankPage(Uri uri) {
    final own = widget.page.uri;
    return uri.host == own.host && uri.path.startsWith('${LiveEndpoints.paymentResultPath}/3d/');
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (BankPage.isReturn(uri)) {
      _return();
      return NavigationDecision.prevent;
    }
    // Banka uygulaması / intent bağlantıları bu akışta açılmaz.
    if (uri.scheme != 'https' && uri.scheme != 'http') return NavigationDecision.prevent;
    if (request.isMainFrame && BankPage.isCallback(uri)) _reply();
    return NavigationDecision.navigate;
  }

  /// Ana çerçevenin yeni adresi (sayfa başladı / adres değişti).
  void _check(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null || !uri.hasScheme) return;
    _current = uri;
    if (BankPage.isReturn(uri)) {
      _return();
    } else if (BankPage.isCallback(uri)) {
      _reply();
    }
  }

  void _reply() {
    if (_replied || _done) return;
    _replied = true;
    widget.onReplied();
  }

  void _return() {
    if (_done) return;
    _done = true;
    widget.onReturned();
  }

  void _fail() {
    if (_done) return;
    _done = true;
    widget.onFailed();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _controller)),
        if (_progress < 100)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: LinearProgressIndicator(value: _progress == 0 ? null : _progress / 100, minHeight: 3, color: p.teal, backgroundColor: p.sf2),
          ),
      ],
    );
  }
}
