import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/router/routes.dart';
import '../../core/services/oidc_browser_flow.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/auth/auth_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../l10n/l10n.dart';

/// Bursa Hesabı dönüşünü giriş ekranı artık beklemiyorken tamamlar ve kişiyi içeri alır (yalnız canlı mod).
///
/// Merkezdeki kayıt sihirbazı (kimlik, SMS kodu, e-posta ve şifre) giriş ekranının 5 dakikalık beklemesini
/// aşabilir ya da işletim sistemi arka plandaki uygulamayı kapatır; merkez yine de dönüş adresine (`…/uygulama/giris-donus` ya da `…/giris/donus`) döner.
/// Önceden bu dönüş boşa düşüyor, kişi hesabını açtığı hâlde giriş ekranında kalıp yeniden "Giriş yap"a basmak
/// zorunda kalıyordu. Artık oturum açılır ve kişi uygulamaya alınır (yönü [onSignedIn] belirler).
class BursaHesapReturnHandler {
  /// [ready]: açılış ekranı işini bitirene kadar bekler (bkz. [waitUntilOffSplash]); [onSignedIn]: oturum açıldı,
  /// kişiyi içeri götür (giriş ekranındaki başarı yönlendirmesiyle aynı).
  BursaHesapReturnHandler({
    required OidcBrowserFlow browser,
    required AuthRepository auth,
    required SessionController session,
    required Future<void> Function() ready,
    required void Function() onSignedIn,
  }) : _browser = browser,
       _auth = auth,
       _session = session,
       _ready = ready,
       _onSignedIn = onSignedIn;

  final OidcBrowserFlow _browser;
  final AuthRepository _auth;
  final SessionController _session;
  final Future<void> Function() _ready;
  final void Function() _onSignedIn;

  /// Dönüş tamamlanırken true: uygulama kabuğu ekranı kilitleyip "Giriş yapılıyor…" gösterir.
  final busy = ValueNotifier<bool>(false);

  /// Tamamlanamayan dönüşün hatası ([AppException] ya da oturumu cihaza yazarken çıkan hata); kabuk kısa bir
  /// uyarı gösterip temizler.
  final failure = ValueNotifier<Object?>(null);

  StreamSubscription<OidcReturn>? _sub;
  Future<void> _queue = Future<void>.value();

  /// Dönüşleri dinlemeye başlar (uygulama açılışında bir kez).
  void start() {
    _sub ??= _browser.lateReturns.listen((ret) => _queue = _queue.then((_) => _complete(ret)));
    _browser.start();
  }

  Future<void> _complete(OidcReturn ret) async {
    // Açılış ekranı oturumu geri yükleyip kendi hedefine gitsin; yoksa onun yönlendirmesi bizimkini ezer.
    await _ready();
    if (_session.isAuthenticated) return; // başka bir turla zaten girildi
    busy.value = true;
    try {
      switch (await _auth.completeBursaHesapReturn(ret)) {
        case Success(:final data):
          await _session.signIn(accessToken: data.accessToken, refreshToken: data.refreshToken, user: data.user.toSessionUser());
          await _session.markOnboardingSeen();
          _onSignedIn();
        case Failure(:final error):
          failure.value = error;
      }
    } on Object catch (e) {
      // Oturum cihaza yazılamadı vb.: kişi giriş ekranında kalır, yeniden deneyebilir.
      debugPrint('[oidc] geç dönüş tamamlanamadı: $e');
      failure.value = e;
    } finally {
      busy.value = false;
    }
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    busy.dispose();
    failure.dispose();
  }
}

/// Açılış ekranı (oturum geri yükleme + uzak yapılandırma) kendi hedefine gidene kadar bekler. Bakım ya da
/// zorunlu güncelleme ekranında kalınırsa tamamlanmaz (o durumda giriş zaten yapılamaz).
Future<void> waitUntilOffSplash(GoRouter router) {
  final delegate = router.routerDelegate;
  bool settled() {
    final path = delegate.currentConfiguration.uri.path;
    return path.isNotEmpty && path != Routes.splash;
  }

  if (settled()) return Future<void>.value();
  final done = Completer<void>();
  void check() {
    if (done.isCompleted || !settled()) return;
    delegate.removeListener(check);
    done.complete();
  }

  delegate.addListener(check);
  return done.future;
}

/// Uygulama kabuğu: [BursaHesapReturnHandler] çalışırken ekranı kilitleyip "Giriş yapılıyor…" gösterir,
/// tamamlanamazsa kısa bir uyarı verir.
class BursaHesapReturnOverlay extends StatefulWidget {
  const BursaHesapReturnOverlay({super.key, required this.handler, required this.child});

  final BursaHesapReturnHandler handler;
  final Widget child;

  @override
  State<BursaHesapReturnOverlay> createState() => _BursaHesapReturnOverlayState();
}

class _BursaHesapReturnOverlayState extends State<BursaHesapReturnOverlay> {
  @override
  void initState() {
    super.initState();
    widget.handler.failure.addListener(_showFailure);
  }

  @override
  void didUpdateWidget(covariant BursaHesapReturnOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.handler != widget.handler) {
      oldWidget.handler.failure.removeListener(_showFailure);
      widget.handler.failure.addListener(_showFailure);
    }
  }

  @override
  void dispose() {
    widget.handler.failure.removeListener(_showFailure);
    super.dispose();
  }

  void _showFailure() {
    final error = widget.handler.failure.value;
    if (error == null || !mounted) return;
    widget.handler.failure.value = null;
    final l = context.l10n;
    final text = switch (error) {
      CancelledException() => l.authBursaHesapCancelled,
      NetworkException() => l.offlineTitle,
      AppException(:final serverMessage?) => serverMessage,
      _ => l.errorMessage,
    };
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: widget.handler.busy,
    child: widget.child,
    builder: (context, busy, child) => Stack(
      children: [
        child!,
        if (busy) const Positioned.fill(child: _SigningIn()),
      ],
    ),
  );
}

class _SigningIn extends StatelessWidget {
  const _SigningIn();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      fit: StackFit.expand,
      children: [
        ModalBarrier(dismissible: false, color: p.scrim),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: p.sf,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3, color: p.teal)),
                      const SizedBox(width: 14),
                      Flexible(child: Text(context.l10n.authLoggingIn, style: AppTypography.body(15, color: p.ink))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
