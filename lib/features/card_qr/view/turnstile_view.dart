import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/a11y.dart';
import '../../../core/widgets/cached_qr.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/card_repository.dart';
import '../../../l10n/l10n.dart';
import '../../opportunities/widgets/ticket_parts.dart';
import '../utils/keep_awake.dart';
import '../view_model/card_view_model.dart';

/// D1b · Turnike / gişe modu (`/kartim/turnike`): koyu tam ekran, parlaklık %100,
/// dev QR (≥ 260 px), 48 px 4 haneli kod, yenileme halkası, tek "Kapat" butonu.
/// 2 dakika sonra kendiliğinden kapanır; son 20 sn'de uyarı ve "Açık tut" çıkar. Ekran okuyucu, Kolay Mod ya da
/// "Mesajlar kendiliğinden kapanmasın" açıksa hiç kapanmaz (WCAG 2.2.1).
class TurnstileView extends StatelessWidget {
  const TurnstileView({super.key, this.autoClose = autoCloseDefault});

  static const autoCloseDefault = Duration(minutes: 2);

  final Duration autoClose;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => CardViewModel(sl<CardRepository>())..load(),
    child: _Body(autoClose: autoClose),
  );
}

class _Body extends StatefulWidget {
  const _Body({required this.autoClose});

  final Duration autoClose;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// Kapanmadan önceki uyarı süresi: bu kadar kala "Açık tut" düğmesi çıkar ve ekran okuyucuya söylenir.
  static const _warnFor = Duration(seconds: 20);

  /// Turnike kodu okutulurken parlaklık %100 ve ekran uykuya geçmez.
  final _awake = KeepAwake();
  Timer? _closeTimer;

  /// Uyarı süresince kapanmaya kalan saniye; null → uyarı yok.
  final _warnLeft = ValueNotifier<int?>(null);

  /// Kendiliğinden kapanma kapalı (ekran okuyucu, Kolay Mod, "Mesajlar kendiliğinden kapanmasın").
  bool? _keepOpen;

  @override
  void initState() {
    super.initState();
    unawaited(_awake.enable());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<CardViewModel>().setActive(true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tercih initState'te okunamaz (MediaQuery); ekran okuyucu sonradan açılırsa sayaç da durur.
    final keep = context.keepMessagesOpen;
    if (keep == _keepOpen) return;
    _keepOpen = keep;
    if (keep) {
      _closeTimer?.cancel();
      _warnLeft.value = null;
    } else {
      _schedule();
    }
  }

  /// Kapanma sayacını (yeniden) kurar: önce sessiz bekleme, son [_warnFor] uyarıyla geçer.
  void _schedule() {
    _closeTimer?.cancel();
    _warnLeft.value = null;
    final warn = widget.autoClose < _warnFor ? widget.autoClose : _warnFor;
    _closeTimer = Timer(widget.autoClose - warn, () => _warn(warn.inSeconds));
  }

  /// Son saniyeler: görünür geri sayım + bir kez sesli uyarı; süre dolunca kapanır.
  void _warn(int seconds) {
    if (!mounted) return;
    _warnLeft.value = seconds;
    context.announce(context.l10n.a11yEventsTurnstileClosingAnnounce(seconds));
    _closeTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = (_warnLeft.value ?? 0) - 1;
      if (left <= 0) {
        t.cancel();
        _close();
      } else {
        _warnLeft.value = left;
      }
    });
  }

  /// Derin bağlantıyla açıldıysa (geri dönülecek sayfa yok) Kartım sekmesine gider.
  void _close() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.card);
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _warnLeft.dispose();
    unawaited(_awake.disable());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Görünüm VM'nin her saniyelik bildirimini dinlemez: QR, kod ve durum yalnız değişince; sayaç satırı [countdown]'la.
    final vm = context.read<CardViewModel>();
    final token = context.select<CardViewModel, String?>((v) => v.token?.token);
    final pin = context.select<CardViewModel, String?>((v) => v.pin);
    final tokenLoading = context.select<CardViewModel, bool>((v) => v.tokenLoading);
    final offline = context.select<CardViewModel, bool>((v) => v.offline);
    final p = context.palette;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: p.onTile,
      // Sığdığında tasarımdaki gibi ortalanır; büyük yazıda / küçük ekranda sayfa kayar, QR ve kod küçülmez.
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            // QR: kartın iç boşlukları düşülmüş genişlik, en çok 340 px (dar ekranda kart taşmasın).
            final size = math.min(viewport.maxWidth - 80, 340.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0.0, viewport.maxHeight - 28)),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      Semantics(
                        header: true,
                        child: Text(l.cardTurnstileTitle, style: AppTypography.display(24, color: p.paper)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.cardTurnstileHint,
                        textAlign: TextAlign.center,
                        style: AppTypography.body(14, weight: FontWeight.w800, color: p.paper.withValues(alpha: .75)),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(AppRadii.card)),
                        child: SizedBox.square(
                          dimension: size,
                          child: token != null
                              ? Semantics(
                                  label: l.cardQrSemantics,
                                  image: true,
                                  excludeSemantics: true,
                                  child: CachedQr(data: token, size: size, background: p.paper),
                                )
                              : Center(
                                  child: tokenLoading
                                      ? CircularProgressIndicator(color: p.onTile)
                                      // Kod alınamayınca ekran okuyucuya kendiliğinden söylenir (WCAG 4.1.3).
                                      : Semantics(
                                          liveRegion: true,
                                          child: Text(
                                            offline ? l.cardOfflineQr : l.cardTokenError,
                                            textAlign: TextAlign.center,
                                            style: AppTypography.body(14, weight: FontWeight.w800, color: p.onTile),
                                          ),
                                        ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (pin != null)
                        Semantics(
                          label: l.cardPinSemantics(spellOut(pin)),
                          excludeSemantics: true,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _DarkPin(code: pin),
                          ),
                        ),
                      const SizedBox(height: 16),
                      ValueListenableBuilder<int>(
                        valueListenable: vm.countdown,
                        builder: (_, secondsLeft, _) => Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ProgressRing(value: vm.ringValue, color: p.cta, size: 32, stroke: 4, track: p.paper.withValues(alpha: .2)),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                l.cardRefreshIn(secondsLeft),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(14, weight: FontWeight.w800, color: p.paper),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_keepOpen == false) ...[
                        const SizedBox(height: 6),
                        ValueListenableBuilder<int?>(
                          valueListenable: _warnLeft,
                          builder: (context, left, _) => left == null
                              ? Text(
                                  l.cardTurnstileAutoClose(widget.autoClose.inMinutes),
                                  textAlign: TextAlign.center,
                                  style: AppTypography.body(12, weight: FontWeight.w700, color: p.paper),
                                )
                              // Kapanmadan önce uyarı ve süreyi uzatan düğme (WCAG 2.2.1).
                              : Column(
                                  children: [
                                    Text(
                                      l.a11yEventsTurnstileClosing(left),
                                      textAlign: TextAlign.center,
                                      style: AppTypography.body(15, weight: FontWeight.w900, color: p.paper),
                                    ),
                                    const SizedBox(height: 8),
                                    AppButton(
                                      label: l.a11yEventsKeepOpen,
                                      variant: AppButtonVariant.buan,
                                      size: AppButtonSize.medium,
                                      expand: false,
                                      onPressed: _schedule,
                                    ),
                                  ],
                                ),
                        ),
                      ],
                      const Spacer(),
                      AppButton(label: l.commonClose, variant: AppButtonVariant.cta, onPressed: _close),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Koyu zeminde 48 px kod kutucukları (beyaz kutu, ink rakam).
class _DarkPin extends StatelessWidget {
  const _DarkPin({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < code.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          // Büyük yazıda kutu rakamla birlikte uzar, rakam kesilmez (WCAG 1.4.4).
          Container(
            constraints: const BoxConstraints(minWidth: 60, minHeight: 72),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: Text(code[i], style: AppTypography.display(48, height: 1, color: p.onTile)),
          ),
        ],
      ],
    );
  }
}
