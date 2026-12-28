import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../network/api_endpoints.dart';
import '../network/app_exception.dart';
import '../network/child_profile_codes.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'app_icon.dart';
import 'app_icons.dart';
import 'auth_gate.dart';
import 'blob.dart';
import 'mascot.dart';
import 'unbroken_text.dart';

/// S4 · Boş durum: blob + uykulu maskot + başlık + tek CTA.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.ctaLabel,
    this.onCta,
    this.secondaryLabel,
    this.onSecondary,
    this.mood = MascotMood.sleepy,
  });

  final String title, message;
  final String? ctaLabel;
  final VoidCallback? onCta;

  /// İkincil eylem (çerçeveli düğme, birincilin altında).
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) => _MascotMessage(
        mood: mood,
        motion: MascotMotion.float,
        title: title,
        message: message,
        actions: [
          if (ctaLabel != null && onCta != null) AppButton(label: ctaLabel!, onPressed: onCta),
          if (secondaryLabel != null && onSecondary != null) ...[
            const SizedBox(height: 8),
            AppButton(
              label: secondaryLabel!,
              onPressed: onSecondary,
              variant: AppButtonVariant.outlineInk,
              size: AppButtonSize.medium,
            ),
          ],
        ],
      );
}

/// S3 · Hata / çevrimdışı: şaşkın maskot + "Tekrar dene" (+ opsiyonel ikincil aksiyon).
class ErrorStateView extends StatefulWidget {
  const ErrorStateView({super.key, required this.error, required this.onRetry, this.secondaryLabel, this.onSecondary});

  final AppException error;
  final Future<void> Function() onRetry;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  State<ErrorStateView> createState() => _ErrorStateViewState();
}

class _ErrorStateViewState extends State<ErrorStateView> {
  bool _busy = false;

  /// Oturum (izole widget testlerinde yok): sayfa "giriş yap" gösterirken giriş yapılınca kendiliğinden yeniden yüklenir.
  SessionController? _session;

  @override
  void initState() {
    super.initState();
    _session = Provider.of<SessionController?>(context, listen: false)?..addListener(_onSession);
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    super.dispose();
  }

  /// Sekme ve alt sayfalar kabukta canlı kalır: girişten dönünce "giriş yap" yerine içerik gelsin.
  void _onSession() {
    if (widget.error is UnauthorizedException && _session?.isAuthenticated == true && !_busy && mounted) _retry();
  }

  Future<void> _retry() async {
    setState(() => _busy = true);
    await widget.onRetry();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    // Oturum gerektiren içerik (misafir ya da süresi dolmuş oturum): hata değil, giriş çağrısı.
    if (widget.error is UnauthorizedException) {
      return _MascotMessage(
        mood: MascotMood.happy,
        motion: MascotMotion.float,
        titleSize: 30,
        title: l.signInWallTitle,
        message: l.signInWallMessage,
        actions: [AppButton(label: l.onbWelcomeAccount, onPressed: () => AuthGate.openLogin(context))],
      );
    }
    final offline = widget.error is NetworkException;
    return _MascotMessage(
      mood: MascotMood.surprised,
      motion: MascotMotion.wobble,
      titleSize: 30,
      title: offline ? l.offlineTitle : l.errorTitle,
      message: offline ? offlineMessageOf(l) : errorMessageOf(context, widget.error),
      actions: [
        AppButton(label: _busy ? l.commonRetrying : l.commonRetry, busy: _busy, onPressed: _busy ? null : _retry),
        if (widget.secondaryLabel != null && widget.onSecondary != null) ...[
          const SizedBox(height: 8),
          AppButton(
            label: widget.secondaryLabel!,
            onPressed: widget.onSecondary,
            variant: AppButtonVariant.outlineInk,
            size: AppButtonSize.medium,
          ),
        ],
      ],
    );
  }
}

/// Canlı sistemde karşılığı olmayan / kapalı özellik mi? (Mock'a düşülmez; ekran gizlenir ya da genel hata gösterilir.)
bool isUnavailable(AppException e) => e is UnavailableException || e.code == UnavailableException.liveUnavailableCode;

/// Çevrimdışı mesajı; canlıda dijital kart / kod olmadığından onlardan söz etmez.
String offlineMessageOf(AppLocalizations l) => ApiConfig.isLive ? l.offlineMessageLive : l.offlineMessage;

/// Hata tipine göre yerelleştirilmiş kısa mesaj (snackbar / satır içi).
String errorMessageOf(BuildContext context, AppException e) => errorMessageFor(context.l10n, e);

/// [errorMessageOf]'un bağlamsız biçimi: istek sürerken ekran yeniden kurulabiliyorsa [l] await'ten önce alınır.
String errorMessageFor(AppLocalizations l, AppException e) {
  if (isUnavailable(e)) return l.errorUnavailable;
  // Çocuk profili 403'ü sunucu metninden önce: gence yönelik kısa, yerelleştirilmiş açıklama.
  if (childProfileMessageFor(l, e) case final m?) return m;
  if (e.serverMessage case final m? when m.isNotEmpty) return m;
  return switch (e) {
    NetworkException() => offlineMessageOf(l),
    MaintenanceException() => l.errorMaintenance,
    NotFoundException() => l.errorNotFound,
    ConflictException() => l.errorConflict,
    ForbiddenException() => l.errorForbidden,
    RateLimitException() => l.errorRateLimit,
    StorageException() => l.errorStorage,
    _ => l.errorMessage,
  };
}

/// Çocuk profili 403 kodu ([ChildProfileCodes]) → metin; başka hata null. Kendi metin eşlemesi olan ekranlar
/// genel metne düşmeden önce bunu sorar ([errorMessageFor] bunu zaten içerir).
String? childProfileMessageFor(AppLocalizations l, AppException e) {
  if (!ChildProfileCodes.matches(e)) return null;
  return e.code == ChildProfileCodes.parentRequired ? l.errorChildParentRequired : l.errorChildPermissionOff;
}

class _MascotMessage extends StatelessWidget {
  const _MascotMessage({
    required this.mood,
    required this.motion,
    required this.title,
    required this.message,
    required this.actions,
    this.titleSize = 28,
  });

  final MascotMood mood;
  final MascotMotion motion;
  final String title, message;
  final List<Widget> actions;

  /// Başlık boyu: boş durum 28 (S4), hata / çevrimdışı 30 (S3).
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight.isFinite ? c.maxHeight : 0),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 230,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Blob(shape: BlobShape.f, color: p.blob, width: 280),
                      Mascot(mood: mood, motion: motion, size: 180),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: UnbrokenText(title, textAlign: TextAlign.center, style: AppTypography.display(titleSize, height: 1.05, color: p.ink)),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(message, textAlign: TextAlign.center, style: AppTypography.body(15, color: p.mut, height: 1.4)),
                ),
                const SizedBox(height: 32),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Çevrimdışısın · kayıtlı içerik gösteriliyor" üst şeridi.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, this.margin = const EdgeInsets.fromLTRB(16, 8, 16, 0)});

  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: margin,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: p.pinkS, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            AppIcon(AppIcons.wifiOff, size: 18, color: p.pinkT, strokeWidth: 2.6),
            const SizedBox(width: 10),
            Expanded(child: Text(context.l10n.offlineBanner, style: AppTypography.body(13, weight: FontWeight.w900, color: p.pinkT))),
          ],
        ),
      ),
    );
  }
}
